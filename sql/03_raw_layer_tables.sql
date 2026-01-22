-- ============================================================================
-- RAW LAYER TABLES - Source System Data with SCD Type 2
-- ============================================================================
-- This script creates raw layer tables for:
--   1. Salesforce.com - Accounts, Contacts, Opportunities
--   2. Oracle ERP - Customers, Vendors, AR Transactions
--   3. Supplier Systems - Products from Ferguson, HD Supply, Grainger, MSC
--
-- All tables implement SCD Type 2 with:
--   • _VALID_FROM, _VALID_TO for temporal validity
--   • _IS_CURRENT flag for current record identification
--   • _ROW_HASH for change detection
--   • Full governance tags from contracts
-- ============================================================================

USE ROLE DATA_ADMIN;
USE DATABASE RAW_DEV;
USE WAREHOUSE MDM_TRANSFORM_WH;

-- ═══════════════════════════════════════════════════════════════════════════
-- SALESFORCE.COM SOURCE TABLES
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA RAW_SALESFORCE;

-- ─────────────────────────────────────────────────────────────────────────────
-- ACCOUNT TABLE (Salesforce Accounts)
-- Contract: salesforce_account_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW (
    -- Primary Key
    SF_ACCOUNT_ID       VARCHAR(18) NOT NULL,
    
    -- Business Columns
    ACCOUNT_NAME        VARCHAR(255) NOT NULL,
    ACCOUNT_TYPE        VARCHAR(50),
    INDUSTRY            VARCHAR(100),
    ANNUAL_REVENUE      NUMBER(18,2),
    NUMBER_OF_EMPLOYEES NUMBER(10),
    WEBSITE             VARCHAR(255),
    PHONE               VARCHAR(40),
    FAX                 VARCHAR(40),
    
    -- Address Fields
    BILLING_STREET      VARCHAR(255),
    BILLING_CITY        VARCHAR(100),
    BILLING_STATE       VARCHAR(80),
    BILLING_POSTAL_CODE VARCHAR(20),
    BILLING_COUNTRY     VARCHAR(80),
    SHIPPING_STREET     VARCHAR(255),
    SHIPPING_CITY       VARCHAR(100),
    SHIPPING_STATE      VARCHAR(80),
    SHIPPING_POSTAL_CODE VARCHAR(20),
    SHIPPING_COUNTRY    VARCHAR(80),
    
    -- Salesforce Metadata
    SF_OWNER_ID         VARCHAR(18),
    SF_PARENT_ID        VARCHAR(18),
    SF_CREATED_DATE     TIMESTAMP_NTZ,
    SF_LAST_MODIFIED_DATE TIMESTAMP_NTZ,
    SF_IS_DELETED       BOOLEAN DEFAULT FALSE,
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024) DEFAULT 'SALESFORCE_API',
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    -- Constraints
    PRIMARY KEY (SF_ACCOUNT_ID, _VALID_FROM)
)
COMMENT = 'Salesforce Account data with SCD Type 2 - Contract: salesforce_account_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'salesforce_account_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.SOURCE_SYSTEM = 'SALESFORCE',
    GOVERNANCE.TAGS.MDM_ENTITY_TYPE = 'CUSTOMER',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'CONFIDENTIAL'
);

-- Apply column-level tags
ALTER TABLE RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW MODIFY COLUMN ACCOUNT_NAME
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'MODERATE', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'PSEUDONYMIZED_ONLY';

ALTER TABLE RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW MODIFY COLUMN BILLING_STREET
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'MODERATE', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'FALSE',
            GOVERNANCE.TAGS.RESIDENCY_REGION = 'ORIGIN';

ALTER TABLE RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW MODIFY COLUMN PHONE
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'LOW', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'FALSE';

-- ─────────────────────────────────────────────────────────────────────────────
-- CONTACT TABLE (Salesforce Contacts)
-- Contract: salesforce_contact_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_SALESFORCE.CONTACT_RAW (
    -- Primary Key
    SF_CONTACT_ID       VARCHAR(18) NOT NULL,
    
    -- Foreign Key
    SF_ACCOUNT_ID       VARCHAR(18),
    
    -- Business Columns
    FIRST_NAME          VARCHAR(40),
    LAST_NAME           VARCHAR(80) NOT NULL,
    SALUTATION          VARCHAR(40),
    TITLE               VARCHAR(128),
    DEPARTMENT          VARCHAR(80),
    EMAIL               VARCHAR(80),
    PHONE               VARCHAR(40),
    MOBILE_PHONE        VARCHAR(40),
    
    -- Address Fields
    MAILING_STREET      VARCHAR(255),
    MAILING_CITY        VARCHAR(100),
    MAILING_STATE       VARCHAR(80),
    MAILING_POSTAL_CODE VARCHAR(20),
    MAILING_COUNTRY     VARCHAR(80),
    
    -- Contact Preferences
    HAS_OPTED_OUT_OF_EMAIL BOOLEAN DEFAULT FALSE,
    DO_NOT_CALL         BOOLEAN DEFAULT FALSE,
    
    -- Salesforce Metadata
    SF_OWNER_ID         VARCHAR(18),
    SF_CREATED_DATE     TIMESTAMP_NTZ,
    SF_LAST_MODIFIED_DATE TIMESTAMP_NTZ,
    SF_IS_DELETED       BOOLEAN DEFAULT FALSE,
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024) DEFAULT 'SALESFORCE_API',
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    PRIMARY KEY (SF_CONTACT_ID, _VALID_FROM)
)
COMMENT = 'Salesforce Contact data with SCD Type 2 - Contract: salesforce_contact_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'salesforce_contact_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.SOURCE_SYSTEM = 'SALESFORCE',
    GOVERNANCE.TAGS.MDM_ENTITY_TYPE = 'CONTACT',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'CONFIDENTIAL'
);

-- Apply PII tags
ALTER TABLE RAW_DEV.RAW_SALESFORCE.CONTACT_RAW MODIFY COLUMN FIRST_NAME
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'HIGH', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'FALSE';

ALTER TABLE RAW_DEV.RAW_SALESFORCE.CONTACT_RAW MODIFY COLUMN LAST_NAME
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'HIGH', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'FALSE';

ALTER TABLE RAW_DEV.RAW_SALESFORCE.CONTACT_RAW MODIFY COLUMN EMAIL
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'HIGH', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'PSEUDONYMIZED_ONLY';

-- ─────────────────────────────────────────────────────────────────────────────
-- OPPORTUNITY TABLE (Salesforce Opportunities)
-- Contract: salesforce_opportunity_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_SALESFORCE.OPPORTUNITY_RAW (
    -- Primary Key
    SF_OPPORTUNITY_ID   VARCHAR(18) NOT NULL,
    
    -- Foreign Keys
    SF_ACCOUNT_ID       VARCHAR(18) NOT NULL,
    SF_CONTACT_ID       VARCHAR(18),
    
    -- Business Columns
    OPPORTUNITY_NAME    VARCHAR(120) NOT NULL,
    AMOUNT              NUMBER(18,2),
    STAGE_NAME          VARCHAR(40),
    PROBABILITY         NUMBER(5,2),
    CLOSE_DATE          DATE,
    TYPE                VARCHAR(40),
    LEAD_SOURCE         VARCHAR(40),
    DESCRIPTION         VARCHAR(4000),
    
    -- Salesforce Metadata
    SF_OWNER_ID         VARCHAR(18),
    SF_CREATED_DATE     TIMESTAMP_NTZ,
    SF_LAST_MODIFIED_DATE TIMESTAMP_NTZ,
    SF_IS_CLOSED        BOOLEAN DEFAULT FALSE,
    SF_IS_WON           BOOLEAN DEFAULT FALSE,
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024) DEFAULT 'SALESFORCE_API',
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    PRIMARY KEY (SF_OPPORTUNITY_ID, _VALID_FROM)
)
COMMENT = 'Salesforce Opportunity data with SCD Type 2 - Contract: salesforce_opportunity_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'salesforce_opportunity_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.SOURCE_SYSTEM = 'SALESFORCE',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'CONFIDENTIAL'
);

-- ═══════════════════════════════════════════════════════════════════════════
-- ORACLE ERP SOURCE TABLES
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA RAW_ORACLE;

-- ─────────────────────────────────────────────────────────────────────────────
-- CUSTOMER TABLE (Oracle ERP Customers)
-- Contract: oracle_customer_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_ORACLE.CUSTOMER_RAW (
    -- Primary Key
    ORA_CUSTOMER_ID     NUMBER(15) NOT NULL,
    
    -- Business Columns
    CUSTOMER_NAME       VARCHAR(360) NOT NULL,
    CUSTOMER_NUMBER     VARCHAR(30),
    CUSTOMER_TYPE       VARCHAR(30),  -- Internal, External
    CUSTOMER_CLASS      VARCHAR(30),
    CREDIT_RATING       VARCHAR(30),
    CREDIT_LIMIT        NUMBER(18,2),
    PAYMENT_TERMS       VARCHAR(30),
    
    -- Tax Information
    TAX_ID              VARCHAR(50),
    TAX_EXEMPT          BOOLEAN DEFAULT FALSE,
    
    -- Address Fields
    ADDRESS_LINE_1      VARCHAR(240),
    ADDRESS_LINE_2      VARCHAR(240),
    CITY                VARCHAR(60),
    STATE               VARCHAR(60),
    POSTAL_CODE         VARCHAR(60),
    COUNTRY             VARCHAR(60),
    
    -- Contact Information
    PHONE_NUMBER        VARCHAR(60),
    FAX_NUMBER          VARCHAR(60),
    EMAIL_ADDRESS       VARCHAR(240),
    
    -- Oracle Metadata
    ORA_CREATED_BY      NUMBER(15),
    ORA_CREATION_DATE   TIMESTAMP_NTZ,
    ORA_LAST_UPDATE_DATE TIMESTAMP_NTZ,
    ORA_STATUS          VARCHAR(1) DEFAULT 'A',  -- A=Active, I=Inactive
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024) DEFAULT 'ORACLE_EBS_EXTRACT',
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    PRIMARY KEY (ORA_CUSTOMER_ID, _VALID_FROM)
)
COMMENT = 'Oracle ERP Customer data with SCD Type 2 - Contract: oracle_customer_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'oracle_customer_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.SOURCE_SYSTEM = 'ORACLE',
    GOVERNANCE.TAGS.MDM_ENTITY_TYPE = 'CUSTOMER',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'CONFIDENTIAL'
);

-- Apply column-level tags
ALTER TABLE RAW_DEV.RAW_ORACLE.CUSTOMER_RAW MODIFY COLUMN CUSTOMER_NAME
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'MODERATE', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'PSEUDONYMIZED_ONLY';

ALTER TABLE RAW_DEV.RAW_ORACLE.CUSTOMER_RAW MODIFY COLUMN TAX_ID
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'HIGH', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'FALSE',
            GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'RESTRICTED';

ALTER TABLE RAW_DEV.RAW_ORACLE.CUSTOMER_RAW MODIFY COLUMN CREDIT_LIMIT
    SET TAG GOVERNANCE.TAGS.PII_TYPE = 'MODERATE', 
            GOVERNANCE.TAGS.AI_ALLOWED = 'AGGREGATED_ONLY';

-- ─────────────────────────────────────────────────────────────────────────────
-- VENDOR TABLE (Oracle ERP Vendors/Suppliers)
-- Contract: oracle_vendor_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_ORACLE.VENDOR_RAW (
    -- Primary Key
    ORA_VENDOR_ID       NUMBER(15) NOT NULL,
    
    -- Business Columns
    VENDOR_NAME         VARCHAR(240) NOT NULL,
    VENDOR_NUMBER       VARCHAR(30),
    VENDOR_TYPE         VARCHAR(30),
    PAYMENT_TERMS       VARCHAR(50),
    PAYMENT_METHOD      VARCHAR(30),
    
    -- Address Fields
    ADDRESS_LINE_1      VARCHAR(240),
    ADDRESS_LINE_2      VARCHAR(240),
    CITY                VARCHAR(60),
    STATE               VARCHAR(60),
    POSTAL_CODE         VARCHAR(60),
    COUNTRY             VARCHAR(60),
    
    -- Contact Information
    PHONE_NUMBER        VARCHAR(60),
    FAX_NUMBER          VARCHAR(60),
    EMAIL_ADDRESS       VARCHAR(240),
    
    -- Oracle Metadata
    ORA_CREATED_BY      NUMBER(15),
    ORA_CREATION_DATE   TIMESTAMP_NTZ,
    ORA_LAST_UPDATE_DATE TIMESTAMP_NTZ,
    ORA_STATUS          VARCHAR(1) DEFAULT 'A',
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024) DEFAULT 'ORACLE_EBS_EXTRACT',
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    PRIMARY KEY (ORA_VENDOR_ID, _VALID_FROM)
)
COMMENT = 'Oracle ERP Vendor data with SCD Type 2 - Contract: oracle_vendor_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'oracle_vendor_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.SOURCE_SYSTEM = 'ORACLE',
    GOVERNANCE.TAGS.MDM_ENTITY_TYPE = 'SUPPLIER',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'CONFIDENTIAL'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- AR TRANSACTION TABLE (Oracle AR Transactions)
-- Contract: oracle_ar_transaction_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_ORACLE.AR_TRANSACTION_RAW (
    -- Primary Key
    ORA_TRANSACTION_ID  NUMBER(15) NOT NULL,
    
    -- Foreign Key
    ORA_CUSTOMER_ID     NUMBER(15) NOT NULL,
    
    -- Business Columns
    TRANSACTION_NUMBER  VARCHAR(30),
    TRANSACTION_TYPE    VARCHAR(30),  -- Invoice, Credit Memo, Debit Memo
    TRANSACTION_DATE    DATE,
    DUE_DATE            DATE,
    AMOUNT              NUMBER(18,2),
    AMOUNT_DUE_REMAINING NUMBER(18,2),
    CURRENCY_CODE       VARCHAR(15),
    STATUS              VARCHAR(30),  -- Open, Closed
    
    -- Oracle Metadata
    ORA_CREATED_BY      NUMBER(15),
    ORA_CREATION_DATE   TIMESTAMP_NTZ,
    ORA_LAST_UPDATE_DATE TIMESTAMP_NTZ,
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024) DEFAULT 'ORACLE_EBS_EXTRACT',
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    PRIMARY KEY (ORA_TRANSACTION_ID, _VALID_FROM)
)
COMMENT = 'Oracle AR Transaction data with SCD Type 2 - Contract: oracle_ar_transaction_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'oracle_ar_transaction_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.SOURCE_SYSTEM = 'ORACLE',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'CONFIDENTIAL'
);

-- ═══════════════════════════════════════════════════════════════════════════
-- SUPPLIER SYSTEM TABLES (Building Materials)
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA RAW_SUPPLIER;

-- ─────────────────────────────────────────────────────────────────────────────
-- PRODUCT TABLE (Products from all suppliers)
-- Contract: supplier_product_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_SUPPLIER.PRODUCT_RAW (
    -- Primary Key
    PRODUCT_ID          VARCHAR(64) NOT NULL,
    
    -- Supplier Information
    SUPPLIER_NAME       VARCHAR(100) NOT NULL,  -- FERGUSON, HD_SUPPLY, GRAINGER, MSC
    SUPPLIER_SKU        VARCHAR(50) NOT NULL,
    
    -- Product Identification
    MFG_PART_NUMBER     VARCHAR(100),
    MANUFACTURER_NAME   VARCHAR(200),
    UPC_CODE            VARCHAR(14),
    EAN_CODE            VARCHAR(13),
    
    -- Product Details
    PRODUCT_NAME        VARCHAR(500) NOT NULL,
    PRODUCT_DESCRIPTION VARCHAR(4000),
    CATEGORY_L1         VARCHAR(100),  -- Top-level category
    CATEGORY_L2         VARCHAR(100),  -- Sub-category
    CATEGORY_L3         VARCHAR(100),  -- Product type
    BRAND               VARCHAR(100),
    
    -- Specifications
    SIZE_VALUE          VARCHAR(50),
    SIZE_UNIT           VARCHAR(20),
    WEIGHT_VALUE        NUMBER(12,4),
    WEIGHT_UNIT         VARCHAR(20),
    COLOR               VARCHAR(50),
    MATERIAL            VARCHAR(100),
    
    -- Pricing
    LIST_PRICE          NUMBER(12,4),
    CURRENCY_CODE       VARCHAR(3) DEFAULT 'USD',
    UNIT_OF_MEASURE     VARCHAR(20),
    MIN_ORDER_QUANTITY  NUMBER(10) DEFAULT 1,
    
    -- Availability
    LEAD_TIME_DAYS      NUMBER(5),
    IS_AVAILABLE        BOOLEAN DEFAULT TRUE,
    IS_DISCONTINUED     BOOLEAN DEFAULT FALSE,
    
    -- Supplier Metadata
    SUPPLIER_CREATED_DATE TIMESTAMP_NTZ,
    SUPPLIER_MODIFIED_DATE TIMESTAMP_NTZ,
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024),
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    PRIMARY KEY (PRODUCT_ID, _VALID_FROM)
)
COMMENT = 'Supplier product catalog with SCD Type 2 - Contract: supplier_product_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'supplier_product_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.MDM_ENTITY_TYPE = 'PRODUCT',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'INTERNAL'
);

-- Apply column-level tags
ALTER TABLE RAW_DEV.RAW_SUPPLIER.PRODUCT_RAW MODIFY COLUMN LIST_PRICE
    SET TAG GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'CONFIDENTIAL',
            GOVERNANCE.TAGS.AI_ALLOWED = 'TRUE';

-- ─────────────────────────────────────────────────────────────────────────────
-- PRICING TABLE (Product Pricing History)
-- Contract: supplier_pricing_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_SUPPLIER.PRICING_RAW (
    -- Primary Key
    PRICE_ID            VARCHAR(64) NOT NULL,
    
    -- Foreign Key
    PRODUCT_ID          VARCHAR(64) NOT NULL,
    
    -- Pricing Details
    PRICE_TYPE          VARCHAR(30),  -- LIST, CONTRACT, PROMOTIONAL
    PRICE_VALUE         NUMBER(12,4) NOT NULL,
    CURRENCY_CODE       VARCHAR(3) DEFAULT 'USD',
    EFFECTIVE_DATE      DATE NOT NULL,
    EXPIRATION_DATE     DATE,
    
    -- Contract Pricing
    CONTRACT_ID         VARCHAR(50),
    CUSTOMER_TIER       VARCHAR(30),
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024),
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    PRIMARY KEY (PRICE_ID, _VALID_FROM)
)
COMMENT = 'Supplier product pricing with SCD Type 2 - Contract: supplier_pricing_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'supplier_pricing_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'CONFIDENTIAL'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- INVENTORY TABLE (Product Inventory)
-- Contract: supplier_inventory_v1
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE TABLE RAW_DEV.RAW_SUPPLIER.INVENTORY_RAW (
    -- Primary Key
    INVENTORY_ID        VARCHAR(64) NOT NULL,
    
    -- Foreign Key
    PRODUCT_ID          VARCHAR(64) NOT NULL,
    
    -- Location
    WAREHOUSE_CODE      VARCHAR(20) NOT NULL,
    WAREHOUSE_NAME      VARCHAR(100),
    REGION              VARCHAR(50),
    
    -- Inventory Details
    QUANTITY_ON_HAND    NUMBER(12) NOT NULL DEFAULT 0,
    QUANTITY_RESERVED   NUMBER(12) DEFAULT 0,
    QUANTITY_AVAILABLE  NUMBER(12) DEFAULT 0,
    REORDER_POINT       NUMBER(12),
    REORDER_QUANTITY    NUMBER(12),
    
    -- Dates
    LAST_COUNT_DATE     DATE,
    NEXT_COUNT_DATE     DATE,
    
    -- System Columns (SCD Type 2)
    _LOADED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _SOURCE_FILE        VARCHAR(1024),
    _ROW_HASH           VARCHAR(64),
    _VALID_FROM         TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    _VALID_TO           TIMESTAMP_NTZ NOT NULL DEFAULT '9999-12-31 23:59:59'::TIMESTAMP_NTZ,
    _IS_CURRENT         BOOLEAN DEFAULT TRUE,
    _VERSION            NUMBER(10) DEFAULT 1,
    
    PRIMARY KEY (INVENTORY_ID, _VALID_FROM)
)
COMMENT = 'Supplier product inventory with SCD Type 2 - Contract: supplier_inventory_v1'
WITH TAG (
    GOVERNANCE.TAGS.CONTRACT_ID = 'supplier_inventory_v1',
    GOVERNANCE.TAGS.CONTRACT_VERSION = '1.0.0',
    GOVERNANCE.TAGS.SCD_TYPE = 'TYPE_2',
    GOVERNANCE.TAGS.DATA_CLASSIFICATION = 'INTERNAL'
);

-- ═══════════════════════════════════════════════════════════════════════════
-- VERIFICATION
-- ═══════════════════════════════════════════════════════════════════════════

SELECT 'RAW Layer Tables Created Successfully' AS STATUS;

SHOW TABLES IN SCHEMA RAW_DEV.RAW_SALESFORCE;
SHOW TABLES IN SCHEMA RAW_DEV.RAW_ORACLE;
SHOW TABLES IN SCHEMA RAW_DEV.RAW_SUPPLIER;

-- Verify tags on a sample table
SELECT 
    OBJECT_NAME,
    COLUMN_NAME,
    TAG_NAME,
    TAG_VALUE
FROM TABLE(
    INFORMATION_SCHEMA.TAG_REFERENCES_ALL_COLUMNS(
        'RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW', 
        'TABLE'
    )
)
ORDER BY OBJECT_NAME, COLUMN_NAME, TAG_NAME;
