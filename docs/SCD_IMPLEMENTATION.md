# SCD (Slowly Changing Dimension) Implementation Guide

This document explains the SCD Type 2 and Type 6 implementations used in the MDM demo.

## Overview

| SCD Type | Purpose | Layer | Tables |
|----------|---------|-------|--------|
| Type 2 | Full history tracking | RAW | All source tables |
| Type 6 | Hybrid (1+2+3) | CURATED | Golden records |

---

## SCD Type 2 - Full History

### Concept

SCD Type 2 preserves complete history by creating a new row for each change, with validity timestamps.

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│  SCD TYPE 2 PATTERN                                                             │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  When a record changes:                                                         │
│  1. Close current record (set _VALID_TO = NOW)                                  │
│  2. Set _IS_CURRENT = FALSE                                                     │
│  3. Insert new record with _VALID_FROM = NOW, _IS_CURRENT = TRUE                │
│                                                                                 │
│  Example:                                                                       │
│  ┌─────────┬──────────────┬──────────────┬─────────────┬────────────┬──────────┐│
│  │ CUST_ID │ NAME         │ ADDRESS      │ _VALID_FROM │ _VALID_TO  │ _CURRENT ││
│  ├─────────┼──────────────┼──────────────┼─────────────┼────────────┼──────────┤│
│  │ C001    │ Acme Corp    │ 123 Main St  │ 2024-01-01  │ 2024-06-15 │ FALSE    ││
│  │ C001    │ Acme Corp    │ 456 Oak Ave  │ 2024-06-15  │ 2024-09-01 │ FALSE    ││
│  │ C001    │ Acme Corp    │ 789 Pine Rd  │ 2024-09-01  │ 9999-12-31 │ TRUE     ││
│  └─────────┴──────────────┴──────────────┴─────────────┴────────────┴──────────┘│
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Implementation in RAW Layer

```sql
-- RAW layer table structure
CREATE TABLE CUSTOMER_RAW (
    -- Business columns
    CUSTOMER_ID     VARCHAR(64),
    CUSTOMER_NAME   VARCHAR(360),
    ADDRESS         VARCHAR(255),
    
    -- SCD Type 2 columns
    _VALID_FROM     TIMESTAMP_NTZ NOT NULL,
    _VALID_TO       TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59',
    _IS_CURRENT     BOOLEAN DEFAULT TRUE,
    _VERSION        NUMBER(10) DEFAULT 1,
    _ROW_HASH       VARCHAR(64),
    
    PRIMARY KEY (CUSTOMER_ID, _VALID_FROM)
);
```

### Query Patterns

```sql
-- Get current records only
SELECT * FROM CUSTOMER_RAW WHERE _IS_CURRENT = TRUE;

-- Get record as of a specific date (point-in-time)
SELECT * FROM CUSTOMER_RAW 
WHERE _VALID_FROM <= '2024-07-01' AND _VALID_TO > '2024-07-01';

-- Get complete history for a customer
SELECT * FROM CUSTOMER_RAW 
WHERE CUSTOMER_ID = 'C001'
ORDER BY _VALID_FROM;

-- Count versions per customer
SELECT CUSTOMER_ID, COUNT(*) AS VERSION_COUNT
FROM CUSTOMER_RAW
GROUP BY CUSTOMER_ID;
```

---

## SCD Type 6 - Hybrid Approach

### Concept

SCD Type 6 combines Types 1, 2, and 3:
- **Type 1**: Current values (overwritten)
- **Type 2**: Full history via validity timestamps
- **Type 3**: Previous values stored in dedicated columns

This provides the best of all worlds:
- Fast access to current values without joins
- Previous values immediately available for comparison
- Complete history via versioning

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│  SCD TYPE 6 PATTERN                                                             │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  Single row contains:                                                           │
│  - Current values (Type 1)                                                      │
│  - Previous values (Type 3)                                                     │
│  - Version tracking (Type 2)                                                    │
│                                                                                 │
│  ┌───────────┬───────────┬─────────────┬──────────────┬───────────┬───────────┐ │
│  │ GOLDEN_ID │ NAME      │ PREV_NAME   │ ADDRESS      │ PREV_ADDR │ _VERSION  │ │
│  ├───────────┼───────────┼─────────────┼──────────────┼───────────┼───────────┤ │
│  │ G001      │ Acme Corp │ Acme Inc    │ 789 Pine Rd  │ 456 Oak   │ 3         │ │
│  └───────────┴───────────┴─────────────┴──────────────┴───────────┴───────────┘ │
│                                                                                 │
│  Benefits:                                                                      │
│  ✓ No join needed for current vs previous comparison                            │
│  ✓ Complete history available in _VALID_FROM/_VALID_TO                          │
│  ✓ Optimized for "show changes" queries                                         │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Implementation in Golden Record Layer

```sql
CREATE TABLE GOLDEN_CUSTOMER (
    GOLDEN_ID           VARCHAR(36) NOT NULL,
    
    -- Current Values (Type 1)
    COMPANY_NAME        VARCHAR(360),
    BILLING_STREET      VARCHAR(255),
    PHONE               VARCHAR(40),
    EMAIL               VARCHAR(240),
    
    -- Previous Values (Type 3)
    PREV_COMPANY_NAME   VARCHAR(360),
    PREV_BILLING_STREET VARCHAR(255),
    PREV_PHONE          VARCHAR(40),
    PREV_EMAIL          VARCHAR(240),
    
    -- History Tracking (Type 2)
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL,
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59',
    _VERSION            NUMBER(10) DEFAULT 1,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    
    PRIMARY KEY (GOLDEN_ID, _VALID_FROM)
);
```

### Update Procedure

```sql
CREATE PROCEDURE UPDATE_GOLDEN_CUSTOMER_SCD6(
    P_GOLDEN_ID VARCHAR,
    P_COMPANY_NAME VARCHAR,
    P_BILLING_STREET VARCHAR,
    P_PHONE VARCHAR
)
RETURNS VARCHAR
AS
$$
BEGIN
    -- Get current values
    SELECT _VERSION, COMPANY_NAME, BILLING_STREET, PHONE
    INTO :current_version, :current_name, :current_street, :current_phone
    FROM GOLDEN_CUSTOMER
    WHERE GOLDEN_ID = P_GOLDEN_ID AND _IS_CURRENT = TRUE;
    
    -- Close current record (Type 2)
    UPDATE GOLDEN_CUSTOMER
    SET _VALID_TO = CURRENT_TIMESTAMP(),
        _IS_CURRENT = FALSE
    WHERE GOLDEN_ID = P_GOLDEN_ID AND _IS_CURRENT = TRUE;
    
    -- Insert new version with previous values (Type 3)
    INSERT INTO GOLDEN_CUSTOMER (
        GOLDEN_ID,
        COMPANY_NAME, BILLING_STREET, PHONE,
        PREV_COMPANY_NAME, PREV_BILLING_STREET, PREV_PHONE,
        _VALID_FROM, _VERSION, _IS_CURRENT
    )
    VALUES (
        P_GOLDEN_ID,
        COALESCE(P_COMPANY_NAME, :current_name),
        COALESCE(P_BILLING_STREET, :current_street),
        COALESCE(P_PHONE, :current_phone),
        :current_name,       -- Store previous values
        :current_street,
        :current_phone,
        CURRENT_TIMESTAMP(),
        :current_version + 1,
        TRUE
    );
    
    RETURN 'Updated to version ' || (:current_version + 1);
END;
$$;
```

### Query Patterns

```sql
-- Get current record with previous values
SELECT 
    GOLDEN_ID,
    COMPANY_NAME AS CURRENT_NAME,
    PREV_COMPANY_NAME AS PREVIOUS_NAME,
    CASE WHEN COMPANY_NAME != PREV_COMPANY_NAME THEN 'CHANGED' ELSE 'SAME' END AS NAME_STATUS
FROM GOLDEN_CUSTOMER
WHERE _IS_CURRENT = TRUE;

-- Records that changed in last 30 days
SELECT *
FROM GOLDEN_CUSTOMER
WHERE _IS_CURRENT = TRUE
  AND _VALID_FROM >= DATEADD('day', -30, CURRENT_DATE())
  AND PREV_COMPANY_NAME IS NOT NULL;

-- Complete history with change tracking
SELECT 
    GOLDEN_ID,
    COMPANY_NAME,
    PREV_COMPANY_NAME,
    _VERSION,
    _VALID_FROM,
    _VALID_TO
FROM GOLDEN_CUSTOMER
WHERE GOLDEN_ID = 'G001'
ORDER BY _VERSION;
```

---

## Comparison of SCD Types

| Feature | Type 2 | Type 6 |
|---------|--------|--------|
| Current values | Single query | Single query |
| Previous values | Requires join | Inline |
| Full history | Complete | Complete |
| Storage | Efficient | Slightly higher |
| Query complexity | Higher for comparisons | Lower |
| Best for | Audit trails | Comparison queries |

---

## When to Use Each Type

### Use SCD Type 2 When:
- You need complete audit history
- Storage efficiency is important
- Point-in-time queries are common
- Previous value comparison is rare

### Use SCD Type 6 When:
- You frequently compare current vs previous values
- Quick change detection is needed
- Golden records need easy "what changed" visibility
- Query simplicity is prioritized

---

## Implementation in This Demo

| Table | SCD Type | Reason |
|-------|----------|--------|
| RAW_SALESFORCE.ACCOUNT_RAW | Type 2 | Complete audit trail |
| RAW_ORACLE.CUSTOMER_RAW | Type 2 | Complete audit trail |
| RAW_SUPPLIER.PRODUCT_RAW | Type 2 | Complete audit trail |
| MDM_GOLDEN.GOLDEN_CUSTOMER | Type 6 | Easy change comparison |
| MDM_GOLDEN.GOLDEN_PRODUCT | Type 6 | Easy change comparison |
