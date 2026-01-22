# MDM Architecture Documentation

## Overview

This document provides detailed architecture diagrams and technical specifications for the Snowflake MDM (Master Data Management) Demo. The architecture is designed to showcase enterprise-grade MDM capabilities including:

- Multi-source data integration (Salesforce, Oracle, Supplier systems)
- ML-powered entity matching and deduplication
- Golden record management with survivorship rules
- SCD Type 2 and Type 6 history tracking
- Data contracts for governance and quality

---

## System Architecture

### High-Level Data Flow

```
┌─────────────────────────────────────────────────────────────────────────────────────────┐
│                            SNOWFLAKE MDM DATA ARCHITECTURE                              │
├─────────────────────────────────────────────────────────────────────────────────────────┤
│                                                                                         │
│  ╔═══════════════════════════════════════════════════════════════════════════════════╗  │
│  ║                           SOURCE SYSTEMS (EXTERNAL)                               ║  │
│  ╠═══════════════════════════════════════════════════════════════════════════════════╣  │
│  ║                                                                                   ║  │
│  ║  ┌───────────────────┐  ┌───────────────────┐  ┌───────────────────────────────┐  ║  │
│  ║  │   SALESFORCE.COM  │  │    ORACLE ERP     │  │      SUPPLIER SYSTEMS         │  ║  │
│  ║  │                   │  │                   │  │                               │  ║  │
│  ║  │  • Accounts       │  │  • Customers      │  │  • Ferguson                   │  ║  │
│  ║  │  • Contacts       │  │  • Vendors        │  │  • HD Supply                  │  ║  │
│  ║  │  • Opportunities  │  │  • AR/AP          │  │  • Grainger                   │  ║  │
│  ║  │  • Leads          │  │  • Orders         │  │  • MSC Industrial             │  ║  │
│  ║  │                   │  │                   │  │                               │  ║  │
│  ║  │  8,000 accounts   │  │  6,000 customers  │  │  100,000 products             │  ║  │
│  ║  └───────────────────┘  └───────────────────┘  └───────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ╚═══════════════════════════════════════════════════════════════════════════════════╝  │
│                                         │                                               │
│                                         ▼                                               │
│  ╔═══════════════════════════════════════════════════════════════════════════════════╗  │
│  ║                        RAW LAYER - RAW_DEV DATABASE                               ║  │
│  ║                        (SCD Type 2 - Full History)                                ║  │
│  ╠═══════════════════════════════════════════════════════════════════════════════════╣  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  RAW_SALESFORCE                                                             │  ║  │
│  ║  │  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐              │  ║  │
│  ║  │  │  ACCOUNT_RAW    │  │  CONTACT_RAW    │  │  OPPORTUNITY_RAW│              │  ║  │
│  ║  │  │  • SF_ID        │  │  • SF_ID        │  │  • SF_ID        │              │  ║  │
│  ║  │  │  • Name         │  │  • FirstName    │  │  • Name         │              │  ║  │
│  ║  │  │  • Address      │  │  • LastName     │  │  • Amount       │              │  ║  │
│  ║  │  │  • _VALID_FROM  │  │  • Email        │  │  • Stage        │              │  ║  │
│  ║  │  │  • _VALID_TO    │  │  • _VALID_FROM  │  │  • CloseDate    │              │  ║  │
│  ║  │  │  • _IS_CURRENT  │  │  • _VALID_TO    │  │  • _VALID_FROM  │              │  ║  │
│  ║  │  │  • _ROW_HASH    │  │  • _IS_CURRENT  │  │  • _VALID_TO    │              │  ║  │
│  ║  │  └─────────────────┘  └─────────────────┘  └─────────────────┘              │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  RAW_ORACLE                                                                 │  ║  │
│  ║  │  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐              │  ║  │
│  ║  │  │  CUSTOMER_RAW   │  │  VENDOR_RAW     │  │  AR_TRANS_RAW   │              │  ║  │
│  ║  │  │  • ORA_CUST_ID  │  │  • ORA_VEND_ID  │  │  • TRANS_ID     │              │  ║  │
│  ║  │  │  • Name         │  │  • Name         │  │  • Amount       │              │  ║  │
│  ║  │  │  • Address      │  │  • Address      │  │  • Type         │              │  ║  │
│  ║  │  │  • _VALID_FROM  │  │  • _VALID_FROM  │  │  • _VALID_FROM  │              │  ║  │
│  ║  │  └─────────────────┘  └─────────────────┘  └─────────────────┘              │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  RAW_SUPPLIER                                                               │  ║  │
│  ║  │  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐              │  ║  │
│  ║  │  │  PRODUCT_RAW    │  │  PRICING_RAW    │  │  INVENTORY_RAW  │              │  ║  │
│  ║  │  │  • SUPPLIER_ID  │  │  • PRICE_ID     │  │  • INV_ID       │              │  ║  │
│  ║  │  │  • SKU          │  │  • SKU          │  │  • SKU          │              │  ║  │
│  ║  │  │  • Name         │  │  • Price        │  │  • Quantity     │              │  ║  │
│  ║  │  │  • Category     │  │  • Effective_DT │  │  • Location     │              │  ║  │
│  ║  │  │  • MFG_PART_NO  │  │  • _VALID_FROM  │  │  • _VALID_FROM  │              │  ║  │
│  ║  │  └─────────────────┘  └─────────────────┘  └─────────────────┘              │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ╚═══════════════════════════════════════════════════════════════════════════════════╝  │
│                                         │                                               │
│                                         ▼                                               │
│  ╔═══════════════════════════════════════════════════════════════════════════════════╗  │
│  ║                      MDM MATCHING LAYER - CURATED_DEV.MDM_MATCHING                ║  │
│  ╠═══════════════════════════════════════════════════════════════════════════════════╣  │
│  ║                                                                                   ║  │
│  ║  ┌──────────────────────────────────────────────────────────────────────────────┐ ║  │
│  ║  │  STEP 1: BLOCKING (Candidate Generation)                                     │ ║  │
│  ║  │  ┌────────────────────────────────────────────────────────────────────────┐  │ ║  │
│  ║  │  │  CUSTOMER_BLOCKING_KEYS                                                │  │ ║  │
│  ║  │  │  • NAME_KEY: First 3 chars of normalized company name                  │  │ ║  │
│  ║  │  │  • POSTAL_KEY: 5-digit postal code                                     │  │ ║  │
│  ║  │  │  • PHONE_KEY: Area code (first 3 digits)                               │  │ ║  │
│  ║  │  │  • EMAIL_DOMAIN: Domain portion of email                               │  │ ║  │
│  ║  │  │                                                                        │  │ ║  │
│  ║  │  │  Result: 12,000 records → ~50,000 candidate pairs                      │  │ ║  │
│  ║  │  └────────────────────────────────────────────────────────────────────────┘  │ ║  │
│  ║  └──────────────────────────────────────────────────────────────────────────────┘ ║  │
│  ║                                         │                                         ║  │
│  ║                                         ▼                                         ║  │
│  ║  ┌──────────────────────────────────────────────────────────────────────────────┐ ║  │
│  ║  │  STEP 2: SIMILARITY SCORING (ML Fuzzy Match)                                 │ ║  │
│  ║  │  ┌────────────────────────────────────────────────────────────────────────┐  │ ║  │
│  ║  │  │  MATCH_CANDIDATE_SCORES                                                │  │ ║  │
│  ║  │  │                                                                        │  │ ║  │
│  ║  │  │  Attribute       │ Algorithm           │ Weight                        │  │ ║  │
│  ║  │  │  ───────────────────────────────────────────────────────────────────── │  │ ║  │
│  ║  │  │  Company Name    │ Jaro-Winkler        │ 0.35                          │  │ ║  │
│  ║  │  │  Address         │ Jaro-Winkler        │ 0.25                          │  │ ║  │
│  ║  │  │  Phone           │ Exact/Normalized    │ 0.20                          │  │ ║  │
│  ║  │  │  Email           │ Domain + Local      │ 0.15                          │  │ ║  │
│  ║  │  │  City/State      │ Exact               │ 0.05                          │  │ ║  │
│  ║  │  │                                                                        │  │ ║  │
│  ║  │  │  COMPOSITE_SCORE = Σ(weight_i × similarity_i)                          │  │ ║  │
│  ║  │  └────────────────────────────────────────────────────────────────────────┘  │ ║  │
│  ║  └──────────────────────────────────────────────────────────────────────────────┘ ║  │
│  ║                                         │                                         ║  │
│  ║                                         ▼                                         ║  │
│  ║  ┌──────────────────────────────────────────────────────────────────────────────┐ ║  │
│  ║  │  STEP 3: CLASSIFICATION & AI RESOLUTION                                      │ ║  │
│  ║  │  ┌────────────────────────────────────────────────────────────────────────┐  │ ║  │
│  ║  │  │  MATCH_DECISIONS                                                       │  │ ║  │
│  ║  │  │                                                                        │  │ ║  │
│  ║  │  │  Score Range     │ Decision         │ Action                           │  │ ║  │
│  ║  │  │  ───────────────────────────────────────────────────────────────────── │  │ ║  │
│  ║  │  │  ≥ 0.95          │ AUTO_MERGE       │ Automatic golden record merge    │  │ ║  │
│  ║  │  │  0.85 - 0.95     │ REVIEW           │ Manual steward review            │  │ ║  │
│  ║  │  │  0.70 - 0.85     │ AI_REVIEW        │ Cortex LLM classification        │  │ ║  │
│  ║  │  │  < 0.70          │ NO_MATCH         │ Separate records                 │  │ ║  │
│  ║  │  │                                                                        │  │ ║  │
│  ║  │  │  🧠 AI Resolution (for complex cases):                                 │  │ ║  │
│  ║  │  │  SNOWFLAKE.CORTEX.COMPLETE('llama3.1-70b', prompt)                     │  │ ║  │
│  ║  │  └────────────────────────────────────────────────────────────────────────┘  │ ║  │
│  ║  └──────────────────────────────────────────────────────────────────────────────┘ ║  │
│  ║                                         │                                         ║  │
│  ║                                         ▼                                         ║  │
│  ║  ┌──────────────────────────────────────────────────────────────────────────────┐ ║  │
│  ║  │  STEP 4: MATCH GROUPS (Transitive Closure)                                   │ ║  │
│  ║  │  ┌────────────────────────────────────────────────────────────────────────┐  │ ║  │
│  ║  │  │  MATCH_GROUPS                                                          │  │ ║  │
│  ║  │  │                                                                        │  │ ║  │
│  ║  │  │  If A matches B, and B matches C, then {A, B, C} form a group          │  │ ║  │
│  ║  │  │                                                                        │  │ ║  │
│  ║  │  │  GROUP_ID │ SOURCE_SYSTEM │ SOURCE_ID │ CONFIDENCE                     │  │ ║  │
│  ║  │  │  G001     │ SALESFORCE    │ SF-12345  │ 0.97                           │  │ ║  │
│  ║  │  │  G001     │ ORACLE        │ ORA-9876  │ 0.95                           │  │ ║  │
│  ║  │  │  G001     │ SALESFORCE    │ SF-12346  │ 0.92                           │  │ ║  │
│  ║  │  └────────────────────────────────────────────────────────────────────────┘  │ ║  │
│  ║  └──────────────────────────────────────────────────────────────────────────────┘ ║  │
│  ║                                                                                   ║  │
│  ╚═══════════════════════════════════════════════════════════════════════════════════╝  │
│                                         │                                               │
│                                         ▼                                               │
│  ╔═══════════════════════════════════════════════════════════════════════════════════╗  │
│  ║                    GOLDEN RECORD LAYER - CURATED_DEV.MDM_GOLDEN                   ║  │
│  ║                              (SCD Type 6 - Hybrid)                                ║  │
│  ╠═══════════════════════════════════════════════════════════════════════════════════╣  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  GOLDEN_CUSTOMER                                                            │  ║  │
│  ║  │                                                                             │  ║  │
│  ║  │  ┌────────────────────────────────────────────────────────────────────────┐ │  ║  │
│  ║  │  │  GOLDEN_ID         │ Master customer identifier (UUID)                 │ │  ║  │
│  ║  │  │                                                                        │ │  ║  │
│  ║  │  │  -- Current Values (Type 1) --                                         │ │  ║  │
│  ║  │  │  COMPANY_NAME      │ Current company name                              │ │  ║  │
│  ║  │  │  BILLING_ADDRESS   │ Current billing address                           │ │  ║  │
│  ║  │  │  PHONE             │ Current phone                                     │ │  ║  │
│  ║  │  │  EMAIL             │ Current email                                     │ │  ║  │
│  ║  │  │                                                                        │ │  ║  │
│  ║  │  │  -- Previous Values (Type 3) --                                        │ │  ║  │
│  ║  │  │  PREV_COMPANY_NAME │ Previous company name                             │ │  ║  │
│  ║  │  │  PREV_ADDRESS      │ Previous address                                  │ │  ║  │
│  ║  │  │  PREV_PHONE        │ Previous phone                                    │ │  ║  │
│  ║  │  │                                                                        │ │  ║  │
│  ║  │  │  -- History Tracking (Type 2) --                                       │ │  ║  │
│  ║  │  │  _VALID_FROM       │ Version start date                                │ │  ║  │
│  ║  │  │  _VALID_TO         │ Version end date                                  │ │  ║  │
│  ║  │  │  _VERSION          │ Version number                                    │ │  ║  │
│  ║  │  │  _IS_CURRENT       │ Current version flag                              │ │  ║  │
│  ║  │  │                                                                        │ │  ║  │
│  ║  │  │  -- Survivorship Metadata --                                           │ │  ║  │
│  ║  │  │  NAME_SOURCE       │ Source system for name                            │ │  ║  │
│  ║  │  │  ADDRESS_SOURCE    │ Source system for address                         │ │  ║  │
│  ║  │  │  MATCH_CONFIDENCE  │ Overall match confidence                          │ │  ║  │
│  ║  │  │  SOURCE_COUNT      │ Number of source records merged                   │ │  ║  │
│  ║  │  └────────────────────────────────────────────────────────────────────────┘ │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  CUSTOMER_XREF (Cross-Reference)                                            │  ║  │
│  ║  │                                                                             │  ║  │
│  ║  │  GOLDEN_ID │ SOURCE_SYSTEM │ SOURCE_ID │ MATCH_SCORE │ LINK_TYPE            │  ║  │
│  ║  │  G001      │ SALESFORCE    │ SF-12345  │ 0.97        │ AUTO                 │  ║  │
│  ║  │  G001      │ ORACLE        │ ORA-9876  │ 0.95        │ AUTO                 │  ║  │
│  ║  │  G001      │ SALESFORCE    │ SF-12346  │ 0.88        │ MANUAL               │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  GOLDEN_PRODUCT (Same SCD Type 6 pattern)                                   │  ║  │
│  ║  │  PRODUCT_XREF (Cross-reference to supplier systems)                         │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ╚═══════════════════════════════════════════════════════════════════════════════════╝  │
│                                         │                                               │
│                                         ▼                                               │
│  ╔═══════════════════════════════════════════════════════════════════════════════════╗  │
│  ║                        SEMANTIC LAYER - SEM_DEV DATABASE                          ║  │
│  ╠═══════════════════════════════════════════════════════════════════════════════════╣  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  SEM_SALES_OPS (Sales Operations Views)                                     │  ║  │
│  ║  │  • VW_CUSTOMER_360          - Complete customer view                        │  ║  │
│  ║  │  • VW_DUPLICATE_CANDIDATES  - Potential duplicates for review               │  ║  │
│  ║  │  • VW_MATCH_QUALITY         - Match confidence metrics                      │  ║  │
│  ║  │  • VW_TERRITORY_CUSTOMERS   - Territory-assigned customers                  │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  SEM_FINANCE (Finance Views)                                                │  ║  │
│  ║  │  • VW_MASTER_REVENUE        - Revenue by golden customer                    │  ║  │
│  ║  │  • VW_CREDIT_RISK           - Credit exposure across systems                │  ║  │
│  ║  │  • VW_AR_AGING_MASTER       - AR aging with deduped customers               │  ║  │
│  ║  │  • VW_RECONCILIATION        - Cross-system revenue reconciliation           │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  SEM_MARKETING (Marketing Views)                                            │  ║  │
│  ║  │  • VW_SEGMENT_ANALYTICS     - Customer segments using golden records        │  ║  │
│  ║  │  • VW_CAMPAIGN_TARGETS      - Deduplicated campaign target lists            │  ║  │
│  ║  │  • VW_CONSENT_DASHBOARD     - Unified consent status                        │  ║  │
│  ║  │  • VW_ENGAGEMENT_SCORE      - Cross-channel engagement                      │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ║  ┌─────────────────────────────────────────────────────────────────────────────┐  ║  │
│  ║  │  SEM_MDM (MDM Governance Views)                                             │  ║  │
│  ║  │  • VW_MDM_HEALTH            - Overall MDM health metrics                    │  ║  │
│  ║  │  • VW_MATCH_REVIEW_QUEUE    - Pending manual reviews                        │  ║  │
│  ║  │  • VW_DATA_QUALITY          - Quality scores by source                      │  ║  │
│  ║  │  • VW_SURVIVORSHIP_AUDIT    - Attribute source tracking                     │  ║  │
│  ║  └─────────────────────────────────────────────────────────────────────────────┘  ║  │
│  ║                                                                                   ║  │
│  ╚═══════════════════════════════════════════════════════════════════════════════════╝  │
│                                                                                         │
└─────────────────────────────────────────────────────────────────────────────────────────┘
```

---

## Survivorship Rules

Survivorship rules determine which source system's values "win" when creating the golden record.

### Customer Attribute Survivorship

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│  SURVIVORSHIP RULES - CUSTOMER                                                  │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  Attribute          │ Rule Type       │ Priority           │ Notes              │
│  ───────────────────┼─────────────────┼────────────────────┼─────────────────   │
│  COMPANY_NAME       │ MOST_RECENT     │ SF → ORA           │ Latest update      │
│  LEGAL_NAME         │ SOURCE_PRIORITY │ ORA → SF           │ ERP is master      │
│  BILLING_ADDRESS    │ SOURCE_PRIORITY │ ORA → SF           │ ERP for billing    │
│  SHIPPING_ADDRESS   │ MOST_COMPLETE   │ SF → ORA           │ Best data wins     │
│  PHONE              │ MOST_COMPLETE   │ SF → ORA           │ Complete number    │
│  EMAIL              │ MOST_RECENT     │ SF → ORA           │ Latest email       │
│  INDUSTRY           │ SOURCE_PRIORITY │ SF → ORA           │ CRM is master      │
│  REVENUE_TIER       │ AGGREGATE       │ N/A                │ Combined revenue   │
│  CREDIT_LIMIT       │ SOURCE_PRIORITY │ ORA → SF           │ ERP is master      │
│  PAYMENT_TERMS      │ SOURCE_PRIORITY │ ORA → SF           │ ERP is master      │
│                                                                                 │
│  Rule Types:                                                                    │
│  • SOURCE_PRIORITY: Use value from highest-priority source                      │
│  • MOST_RECENT: Use most recently updated value                                 │
│  • MOST_COMPLETE: Use value with most complete data                             │
│  • AGGREGATE: Combine/calculate from all sources                                │
│  • MANUAL: Requires human decision                                              │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Product Attribute Survivorship

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│  SURVIVORSHIP RULES - PRODUCT                                                   │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  Attribute          │ Rule Type       │ Priority               │ Notes          │
│  ───────────────────┼─────────────────┼────────────────────────┼─────────────   │
│  PRODUCT_NAME       │ MOST_COMPLETE   │ FERGUSON → HD → GRAIN  │ Best desc      │
│  MFG_PART_NUMBER    │ SOURCE_PRIORITY │ MANUFACTURER           │ MFG is master  │
│  UPC_CODE           │ MOST_COMPLETE   │ Any                    │ Any valid      │
│  CATEGORY           │ HARMONIZED      │ Internal taxonomy      │ Standardized   │
│  LIST_PRICE         │ MOST_RECENT     │ Any                    │ Latest price   │
│  UNIT_OF_MEASURE    │ SOURCE_PRIORITY │ FERGUSON → HD → GRAIN  │ Standard UOM   │
│  LEAD_TIME          │ AGGREGATE       │ N/A                    │ Average        │
│  MIN_ORDER_QTY      │ MINIMUM         │ N/A                    │ Lowest value   │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘
```

---

## SCD Implementation Details

### SCD Type 2 (RAW Layer)

Full history tracking with version records:

```sql
-- Example: Customer address change
-- Before change:
CUST_ID | NAME      | ADDRESS      | _VALID_FROM | _VALID_TO  | _IS_CURRENT
C001    | Acme Corp | 123 Main St  | 2024-01-01  | 9999-12-31 | TRUE

-- After address update:
CUST_ID | NAME      | ADDRESS      | _VALID_FROM | _VALID_TO  | _IS_CURRENT
C001    | Acme Corp | 123 Main St  | 2024-01-01  | 2024-06-15 | FALSE
C001    | Acme Corp | 456 Oak Ave  | 2024-06-15  | 9999-12-31 | TRUE
```

### SCD Type 6 (Golden Record Layer)

Hybrid approach combining Types 1, 2, and 3:

```sql
-- Golden record with Type 6 pattern
GOLDEN_ID | NAME      | PREV_NAME  | ADDRESS     | PREV_ADDRESS | _VALID_FROM | _VERSION
G001      | Acme Corp | Acme Inc   | 456 Oak Ave | 123 Main St  | 2024-06-15  | 3

-- Benefits:
-- 1. Current values immediately accessible (Type 1)
-- 2. Previous values for comparison without joins (Type 3)
-- 3. Full history via _VALID_FROM/_VALID_TO (Type 2)
```

---

## Role-Based Access Control

```
                   ACCOUNTADMIN
                        │
                   DATA_ADMIN  ◄── Owns all MDM objects
                        │
    ┌───────────────────┼───────────────────┐
    │                   │                   │
DATA_ENGINEER      MDM_STEWARD        DATA_STEWARD
    │                   │                   │
    │              ┌────┴────┐              │
    │              │         │              │
    └──────►  SALES_OPS   FINANCE  ◄───────┘
                   │         │
                   │    MARKETING
                   │         │
                   └────┬────┘
                        │
                   BI_VIEWER

Roles:
• DATA_ADMIN:   Full access, can configure matching rules
• MDM_STEWARD:  Manages match review queue, survivorship rules
• SALES_OPS:    Customer 360 views, duplicate reports
• FINANCE:      Revenue reconciliation, credit management
• MARKETING:    Segment analytics, campaign targeting
• BI_VIEWER:    Read-only dashboards
```

---

## Data Quality Framework

### Quality Dimensions

| Dimension | Description | Example Rules |
|-----------|-------------|---------------|
| **Completeness** | Required fields populated | Email, phone must have value |
| **Accuracy** | Data matches reality | Address validation |
| **Consistency** | Same entity, same values | Name spelling consistent |
| **Timeliness** | Data is current | Last update within SLA |
| **Uniqueness** | No unintended duplicates | Single golden record per entity |
| **Validity** | Data conforms to format | Email regex, phone format |

### Quality Scoring

```
RECORD_QUALITY_SCORE = (
    0.25 × COMPLETENESS_SCORE +
    0.20 × ACCURACY_SCORE +
    0.20 × CONSISTENCY_SCORE +
    0.15 × TIMELINESS_SCORE +
    0.10 × UNIQUENESS_SCORE +
    0.10 × VALIDITY_SCORE
)
```

---

## Monitoring & Observability

### Key MDM Metrics

| Metric | Description | Target |
|--------|-------------|--------|
| Match Rate | % of records matched to golden | >85% |
| Auto-Merge Rate | % merged without review | >70% |
| False Positive Rate | Incorrect matches | <5% |
| Review Queue Size | Pending manual reviews | <100 |
| Golden Coverage | % entities with golden record | >95% |
| Cross-System Link Rate | Multi-source golden records | >80% |
| SCD Completeness | History tracking accuracy | 100% |

### Alert Thresholds

```yaml
alerts:
  - name: high_duplicate_rate
    condition: "NEW_DUPLICATE_RATE > 10%"
    severity: warning
    
  - name: match_quality_degradation
    condition: "AVG_MATCH_SCORE < 0.80"
    severity: error
    
  - name: review_queue_backlog
    condition: "PENDING_REVIEWS > 500"
    severity: warning
    
  - name: golden_record_orphans
    condition: "ORPHAN_XREFS > 0"
    severity: error
```

---

## Technology Stack

| Component | Technology | Purpose |
|-----------|------------|---------|
| Data Platform | Snowflake | Storage, compute, governance |
| Matching Engine | SQL + UDFs | Fuzzy matching algorithms |
| AI Resolution | Cortex LLM | Complex entity resolution |
| Transformation | Dynamic Tables | Automated refresh |
| Governance | Horizon Tags | Classification, lineage |
| Visualization | Streamlit | MDM dashboard |
| Natural Language | Cortex Analyst | Query interface |
