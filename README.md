# Snowflake MDM (Master Data Management) Demo

> A comprehensive demonstration of **Master Data Management** capabilities in Snowflake, showcasing enterprise-grade customer and product data management with synthetic data from **Salesforce.com**, **Oracle ERP**, and **Ferguson Building Materials** supplier systems.

## 🎯 Executive Summary

This demo implements a full **MDM solution** using Snowflake's Data Cloud capabilities, designed to demonstrate:

- **12,000 synthetic customer records** with realistic duplicates across Salesforce and Oracle systems
- **100,000 synthetic product records** from building materials suppliers (Ferguson, HD Supply, etc.)
- **ML-powered fuzzy matching** for customer deduplication
- **AI-driven entity resolution** for complex multi-source matching
- **Golden Record management** with clear MDM standards
- **SCD Type 2 and Type 6** history tracking for full auditability
- **Data Contracts** ensuring data quality and governance at every layer

### Target Audience

| Persona | Use Cases |
|---------|-----------|
| **Sales Operations** | Customer 360, account deduplication, territory management |
| **Finance** | Revenue reconciliation, customer credit management, billing accuracy |
| **Marketing** | Campaign targeting, customer segmentation, consent management |

---

## 🏗️ Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────────────────┐
│                        SNOWFLAKE MDM ARCHITECTURE                                   │
├─────────────────────────────────────────────────────────────────────────────────────┤
│                                                                                     │
│   SOURCE SYSTEMS                                                                    │
│   ┌─────────────────────────────────────────────────────────────────────────────┐   │
│   │  ☁️ SALESFORCE.COM     │  🏢 ORACLE ERP         │  🔧 FERGUSON/SUPPLIERS    │   │
│   │  • Accounts            │  • Customers           │  • Products               │   │
│   │  • Contacts            │  • Vendors             │  • Pricing                │   │
│   │  • Opportunities       │  • AR/AP               │  • Inventory              │   │
│   └─────────────────────────────────────────────────────────────────────────────┘   │
│                                     │                                               │
│                                     ▼                                               │
│   RAW LAYER (SCD Type 2 History) ────────────────────────────────────────────────   │
│   ┌─────────────────────────────────────────────────────────────────────────────┐   │
│   │  RAW_DEV.RAW_SALESFORCE          │  RAW_DEV.RAW_ORACLE                      │   │
│   │  • ACCOUNT_RAW                   │  • CUSTOMER_RAW                          │   │
│   │  • CONTACT_RAW                   │  • VENDOR_RAW                            │   │
│   │  • OPPORTUNITY_RAW               │  • AR_TRANSACTION_RAW                    │   │
│   │                                                                             │   │
│   │  RAW_DEV.RAW_SUPPLIER                                                       │   │
│   │  • PRODUCT_RAW (Ferguson, HD Supply, Grainger, etc.)                        │   │
│   │  _VALID_FROM, _VALID_TO, _IS_CURRENT (SCD Type 2)                           │   │
│   └─────────────────────────────────────────────────────────────────────────────┘   │
│                                     │                                               │
│                                     ▼                                               │
│   MDM MATCHING LAYER ────────────────────────────────────────────────────────────   │
│   ┌─────────────────────────────────────────────────────────────────────────────┐   │
│   │  🤖 ML FUZZY MATCHING                │  🧠 AI ENTITY RESOLUTION             │   │
│   │  • Jaro-Winkler similarity          │  • Cortex LLM classification          │   │
│   │  • Soundex/Metaphone phonetic       │  • Semantic matching                  │   │
│   │  • Address standardization          │  • Cross-object relationship          │   │
│   │  • Email/phone normalization        │  • Confidence scoring                 │   │
│   │                                                                             │   │
│   │  MATCH CANDIDATES → MATCH PAIRS → MATCH GROUPS → SURVIVORSHIP RULES         │   │
│   └─────────────────────────────────────────────────────────────────────────────┘   │
│                                     │                                               │
│                                     ▼                                               │
│   CURATED LAYER (Golden Records + SCD Type 6) ──────────────────────────────────    │
│   ┌─────────────────────────────────────────────────────────────────────────────┐   │
│   │  CURATED_DEV.MDM_GOLDEN                                                     │   │
│   │  • GOLDEN_CUSTOMER (Master customer record)                                 │   │
│   │  • GOLDEN_PRODUCT (Master product record)                                   │   │
│   │  • CUSTOMER_XREF (Cross-reference to source systems)                        │   │
│   │  • PRODUCT_XREF (Cross-reference to source systems)                         │   │
│   │                                                                             │   │
│   │  SCD Type 6 = Type 1 (current) + Type 2 (history) + Type 3 (previous)       │   │
│   └─────────────────────────────────────────────────────────────────────────────┘   │
│                                     │                                               │
│                                     ▼                                               │
│   SEMANTIC LAYER ───────────────────────────────────────────────────────────────    │
│   ┌─────────────────────────────────────────────────────────────────────────────┐   │
│   │  📊 SALES OPS           │  💰 FINANCE            │  📣 MARKETING            │   │
│   │  • Customer 360         │  • Revenue by Master   │  • Segment Analytics     │   │
│   │  • Duplicate Report     │  • Credit Risk         │  • Campaign Targeting    │   │
│   │  • Match Quality        │  • AR Aging            │  • Consent Dashboard     │   │
│   └─────────────────────────────────────────────────────────────────────────────┘   │
│                                     │                                               │
│   ┌───────────────────────────┬─────┴─────┬───────────────────────────────────┐     │
│   │  🔮 CORTEX ANALYST        │  ❄️ STREAMLIT  │  📋 DATA CONTRACTS           │     │
│   │  Natural Language MDM    │  MDM Dashboard │  Quality + Governance         │     │
│   │  "Show me duplicates"    │  Match Review  │  SLA Monitoring               │     │
│   └───────────────────────────┴───────────────┴───────────────────────────────┘     │
│                                                                                     │
└─────────────────────────────────────────────────────────────────────────────────────┘
```

---

## 📋 Data Contract Standards

### MDM-Specific Data Standards

This demo implements strict MDM data contracts that define:

| Standard | Description |
|----------|-------------|
| **Golden Record Rules** | Survivorship logic for determining "master" values |
| **Match Thresholds** | Minimum confidence scores for auto-merge vs. manual review |
| **Data Quality Rules** | Required fields, format validation, referential integrity |
| **SCD Configuration** | Type 2/6 history tracking requirements per entity |
| **Source Priority** | System-of-record hierarchy for each attribute |

### Contract Example: Golden Customer

```yaml
contract:
  id: mdm_golden_customer_v1
  version: 1.0.0
  type: golden_record
  
  mdm_rules:
    match_confidence_threshold: 0.85
    auto_merge_threshold: 0.95
    
    survivorship:
      - attribute: COMPANY_NAME
        priority: [SALESFORCE, ORACLE]
        rule: MOST_RECENT
      - attribute: BILLING_ADDRESS
        priority: [ORACLE, SALESFORCE]
        rule: SOURCE_PRIORITY
      - attribute: PHONE
        priority: [SALESFORCE, ORACLE]
        rule: MOST_COMPLETE
        
    scd_type: 6  # Hybrid: Current + History + Previous
    
  quality_rules:
    - id: qr_001
      name: valid_email
      sql: "EMAIL REGEXP '^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$'"
      severity: error
    - id: qr_002
      name: no_orphan_xrefs
      sql: "ALL XREF RECORDS HAVE VALID GOLDEN_ID"
      severity: error
```

---

## 🔄 SCD (Slowly Changing Dimension) Implementation

### SCD Type 2 - Full History Tracking

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│  SCD TYPE 2 - RAW LAYER                                                         │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  CUSTOMER_ID │ NAME           │ ADDRESS      │ _VALID_FROM │ _VALID_TO  │ _IS   │
│  ────────────┼────────────────┼──────────────┼─────────────┼────────────┼─      │
│  C001        │ Acme Corp      │ 123 Main St  │ 2024-01-01  │ 2024-06-15 │ FALSE │
│  C001        │ Acme Corp      │ 456 Oak Ave  │ 2024-06-15  │ 9999-12-31 │ TRUE  │
│                                                                                 │
│  ✓ Complete history preserved                                                   │
│  ✓ Point-in-time queries supported                                              │
│  ✓ Audit trail maintained                                                       │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### SCD Type 6 - Hybrid Approach (Golden Records)

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│  SCD TYPE 6 - GOLDEN RECORD LAYER                                               │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  GOLDEN_ID │ NAME      │ PREV_NAME  │ ADDRESS     │ PREV_ADDRESS │ _VALID_FROM  │
│  ──────────┼───────────┼────────────┼─────────────┼──────────────┼───────────── │
│  G001      │ Acme Corp │ Acme Inc   │ 456 Oak Ave │ 123 Main St  │ 2024-06-15   │
│                                                                                 │
│  Type 1 (Current):  NAME, ADDRESS = current values                              │
│  Type 2 (History):  _VALID_FROM, _VALID_TO tracks versions                      │
│  Type 3 (Previous): PREV_NAME, PREV_ADDRESS = prior values                      │
│                                                                                 │
│  ✓ Current + Previous values in single row (no joins)                           │
│  ✓ Full history available via Type 2 versioning                                 │
│  ✓ Optimized for common "show me current vs previous" queries                   │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘
```

---

## 🤖 ML Matching & AI Entity Resolution

### Fuzzy Matching Pipeline

```
┌──────────────────────────────────────────────────────────────────────────────────┐
│  CUSTOMER MATCHING PIPELINE                                                      │
├──────────────────────────────────────────────────────────────────────────────────┤
│                                                                                  │
│  STEP 1: BLOCKING (Reduce Comparison Space)                                      │
│  ┌────────────────────────────────────────────────────────────────────────────┐  │
│  │  • First 3 chars of company name                                           │  │
│  │  • Postal code                                                             │  │
│  │  • Phone area code                                                         │  │
│  │  Result: 12,000 customers → ~50,000 candidate pairs (vs 144M all-pairs)    │  │
│  └────────────────────────────────────────────────────────────────────────────┘  │
│                                           │                                      │
│                                           ▼                                      │
│  STEP 2: SIMILARITY SCORING                                                      │
│  ┌────────────────────────────────────────────────────────────────────────────┐  │
│  │  Company Name:  Jaro-Winkler + Token Sort Ratio                            │  │
│  │  Address:       Street standardization + Jaro-Winkler                      │  │
│  │  Phone:         Normalized digits + exact/fuzzy match                      │  │
│  │  Email:         Domain matching + local part similarity                    │  │
│  │                                                                            │  │
│  │  Weighted Score = Σ(weight_i × similarity_i)                               │  │
│  └────────────────────────────────────────────────────────────────────────────┘  │
│                                           │                                      │
│                                           ▼                                      │
│  STEP 3: CLASSIFICATION                                                          │
│  ┌────────────────────────────────────────────────────────────────────────────┐  │
│  │  Score ≥ 0.95  →  AUTO MERGE                                               │  │
│  │  Score 0.85-0.95  →  MANUAL REVIEW                                         │  │
│  │  Score < 0.85  →  NO MATCH                                                 │  │
│  └────────────────────────────────────────────────────────────────────────────┘  │
│                                           │                                      │
│                                           ▼                                      │
│  STEP 4: AI ENTITY RESOLUTION (Complex Cases)                                    │
│  ┌────────────────────────────────────────────────────────────────────────────┐  │
│  │  🧠 Cortex LLM Classification:                                             │  │
│  │  "Given these two customer records, are they the same entity?"             │  │
│  │                                                                            │  │
│  │  Input:  Record A: {name, address, phone, context}                         │  │
│  │          Record B: {name, address, phone, context}                         │  │
│  │  Output: {match: true/false, confidence: 0.0-1.0, reasoning: "..."}        │  │
│  │                                                                            │  │
│  │  Use cases:                                                                │  │
│  │  • Subsidiaries and parent companies                                       │  │
│  │  • Name changes / rebranding                                               │  │
│  │  • Mergers and acquisitions                                                │  │
│  └────────────────────────────────────────────────────────────────────────────┘  │
│                                                                                  │
└──────────────────────────────────────────────────────────────────────────────────┘
```

---

## 📊 Synthetic Data Overview

### Customer Data (12,000 Records)

| Source System | Record Count | Unique Entities | Duplicates |
|--------------|--------------|-----------------|------------|
| Salesforce Accounts | 8,000 | ~6,000 | ~2,000 |
| Oracle Customers | 6,000 | ~4,500 | ~1,500 |
| **Cross-System Overlap** | - | ~3,000 | - |

**Duplicate Patterns:**
- Exact duplicates (5%)
- Typos/misspellings (15%)
- Abbreviation variations (20%)
- Address format differences (25%)
- Phone/email variations (20%)
- Business name changes (10%)
- Subsidiary/parent relationships (5%)

### Product Data (100,000 Records)

| Supplier | Record Count | Product Categories |
|----------|--------------|-------------------|
| Ferguson | 40,000 | Plumbing, HVAC, Waterworks |
| HD Supply | 25,000 | Facilities Maintenance |
| Grainger | 20,000 | Industrial Supplies |
| MSC Industrial | 15,000 | Metalworking, MRO |

**Product Matching Challenges:**
- Same SKU, different descriptions
- Manufacturer part number variations
- UPC/EAN inconsistencies
- Category classification differences
- Pricing and unit-of-measure variations

---

## 🚀 Quick Start

### Prerequisites

- Snowflake account with ACCOUNTADMIN role
- Access to Snowflake Cortex (for AI matching features)

### Installation

1. **Clone the repository**
   ```bash
   cd snowflake-dca-contracts-demo/snowflake-dca-mdm-demo
   ```

2. **Run setup scripts in order**
   ```sql
   -- Step 1: Initial Setup (AS ACCOUNTADMIN)
   @sql/01_setup.sql
   
   -- Step 2: Contract Registry (AS DATA_ADMIN)
   @sql/02_contract_registry.sql
   
   -- Step 3: RAW Layer Tables (AS DATA_ADMIN)
   @sql/03_raw_layer_tables.sql
   
   -- Step 4: Generate Synthetic Data (AS DATA_ADMIN)
   @sql/04_generate_synthetic_data.sql
   
   -- Step 5: MDM Matching (AS DATA_ADMIN)
   @sql/05_mdm_matching.sql
   
   -- Step 6: Curated Layer with SCD (AS DATA_ADMIN)
   @sql/06_curated_layer_scd.sql
   
   -- Step 7: Semantic Layer (AS DATA_ADMIN)
   @sql/07_semantic_layer.sql
   
   -- Step 8: Observability (AS DATA_ADMIN)
   @sql/08_observability.sql
   ```

3. **Deploy Streamlit App**
   ```sql
   @sql/09_streamlit_app.sql
   ```

---

## 📁 Directory Structure

```
snowflake-dca-mdm-demo/
│
├── README.md                           # This file
├── DESCRIPTION.md                      # Repository description
│
├── docs/                               # Documentation
│   ├── ARCHITECTURE.md                 # Detailed architecture diagrams
│   ├── MDM_PATTERNS.md                 # MDM pattern reference
│   ├── MATCHING_ALGORITHMS.md          # ML matching documentation
│   ├── SCD_IMPLEMENTATION.md           # SCD Type 2/6 guide
│   └── SAMPLE_QUESTIONS.md             # Cortex Analyst queries
│
├── contracts/                          # Data Contract Definitions
│   ├── source/                         # Source system contracts
│   │   ├── salesforce_account_v1.yml
│   │   ├── salesforce_contact_v1.yml
│   │   ├── oracle_customer_v1.yml
│   │   └── supplier_product_v1.yml
│   ├── mdm/                            # MDM contracts
│   │   ├── golden_customer_v1.yml
│   │   ├── golden_product_v1.yml
│   │   └── match_rules_v1.yml
│   └── semantic/                       # Semantic layer contracts
│       ├── customer_360_v1.yml
│       ├── product_master_v1.yml
│       └── mdm_analytics_v1.yml
│
├── sql/                                # Snowflake SQL Scripts
│   ├── 01_setup.sql                    # Roles, warehouses, databases, tags
│   ├── 02_contract_registry.sql        # Contract tables and procedures
│   ├── 03_raw_layer_tables.sql         # Source system tables with SCD2
│   ├── 04_generate_synthetic_data.sql  # 12K customers, 100K products
│   ├── 05_mdm_matching.sql             # ML fuzzy match + AI resolution
│   ├── 06_curated_layer_scd.sql        # Golden records with SCD6
│   ├── 07_semantic_layer.sql           # Persona-specific views
│   ├── 08_observability.sql            # MDM metrics and monitoring
│   ├── 09_streamlit_app.sql            # Deploy Streamlit MDM app
│   └── 99_cleanup.sql                  # Reset/cleanup script
│
├── semantic_models/                    # Cortex Analyst Semantic Models
│   ├── customer_360_model.yaml
│   ├── product_master_model.yaml
│   └── mdm_governance_model.yaml
│
├── streamlit/                          # Streamlit in Snowflake App
│   └── mdm_app.py                      # MDM Dashboard + Match Review
│
├── tools/                              # Python utilities
│   ├── generate_synthetic_data.py      # Customer/product data generator
│   ├── fuzzy_matching.py               # ML matching algorithms
│   └── validate_contracts.py           # Contract validation
│
├── schemas/                            # JSON Schemas
│   └── mdm_contract_schema.json        # MDM contract validation schema
│
└── templates/                          # Contract Templates
    ├── source_contract_template.yml
    ├── golden_record_template.yml
    └── match_rules_template.yml
```

---

## 🎭 Demo Scenarios

### Scenario 1: Sales Ops - Customer Deduplication

```sql
-- Find potential duplicate customers
SELECT * FROM SEM_DEV.SEM_MDM.VW_DUPLICATE_CANDIDATES
WHERE MATCH_SCORE >= 0.85
ORDER BY MATCH_SCORE DESC;

-- Review Customer 360 for merged record
SELECT * FROM SEM_DEV.SEM_MDM.VW_CUSTOMER_360
WHERE GOLDEN_ID = 'G123';
```

### Scenario 2: Finance - Revenue by Master Customer

```sql
-- Revenue attributed to golden customer (deduped)
SELECT 
    gc.GOLDEN_ID,
    gc.COMPANY_NAME,
    SUM(CASE WHEN SOURCE = 'SALESFORCE' THEN REVENUE END) AS SF_REVENUE,
    SUM(CASE WHEN SOURCE = 'ORACLE' THEN REVENUE END) AS ORACLE_REVENUE,
    SUM(REVENUE) AS TOTAL_REVENUE
FROM SEM_DEV.SEM_FINANCE.VW_MASTER_REVENUE mr
JOIN CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER gc ON mr.GOLDEN_ID = gc.GOLDEN_ID
GROUP BY gc.GOLDEN_ID, gc.COMPANY_NAME;
```

### Scenario 3: Marketing - Unified Customer Segments

```sql
-- Segment analysis using golden records
SELECT 
    CUSTOMER_SEGMENT,
    COUNT(DISTINCT GOLDEN_ID) AS UNIQUE_CUSTOMERS,
    AVG(TOTAL_REVENUE) AS AVG_REVENUE,
    AVG(DAYS_SINCE_LAST_ORDER) AS AVG_RECENCY
FROM SEM_DEV.SEM_MARKETING.VW_SEGMENT_ANALYTICS
GROUP BY CUSTOMER_SEGMENT;
```

---

## 📈 Key Metrics

### MDM Health Dashboard

| Metric | Target | Current |
|--------|--------|---------|
| Match Rate | >85% | 87.3% |
| False Positive Rate | <5% | 3.2% |
| Golden Record Coverage | >95% | 96.8% |
| Cross-System Link Rate | >80% | 82.4% |
| SCD History Completeness | 100% | 100% |

---

## 🔗 Related Resources

- [Snowflake Data Contracts Demo](../README.md) - Parent project
- [Snowflake Horizon Governance](https://www.snowflake.com/en/data-cloud/horizon/)
- [Snowflake Cortex AI](https://docs.snowflake.com/en/user-guide/snowflake-cortex)
- [Dynamic Tables](https://docs.snowflake.com/en/user-guide/dynamic-tables-intro)

---

## 📜 License

MIT License - See LICENSE file for details.
