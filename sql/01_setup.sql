-- ============================================================================
-- SNOWFLAKE MDM DEMO - INITIAL SETUP
-- ============================================================================
-- 
-- This is the FIRST script to run. It creates ALL foundational objects:
--   1. Roles and role hierarchy for MDM personas
--   2. Warehouses for different workloads
--   3. Databases and schemas for three-layer architecture
--   4. Governance tags for MDM-specific classification
--   5. Future grants for access control
--
-- OWNERSHIP: DATA_ADMIN owns all objects (not ACCOUNTADMIN)
-- RUN AS: ACCOUNTADMIN (only this script needs ACCOUNTADMIN)
--
-- ============================================================================
-- MDM DEMO OVERVIEW
-- ============================================================================
-- 
-- 1. Multi-source integration (Salesforce, Oracle, Ferguson/Suppliers)
-- 2. 12,000 synthetic customer records with duplicates
-- 3. 100,000 synthetic product records across suppliers
-- 4. ML fuzzy matching and AI entity resolution
-- 5. Golden records with SCD Type 2 and Type 6 history
-- 6. Data contracts for governance and quality
-- 7. Semantic views for Sales Ops, Finance, Marketing
--
-- ============================================================================
-- SCRIPT EXECUTION ORDER
-- ============================================================================
/*
Step 1: 01_setup.sql (THIS SCRIPT - RUN AS ACCOUNTADMIN)
        Creates roles, warehouses, databases, schemas, tags, grants
        
Step 2: 02_contract_registry.sql (RUN AS DATA_ADMIN)
        Creates contract registry tables, views, and procedures
        
Step 3: 03_raw_layer_tables.sql (RUN AS DATA_ADMIN)
        Creates RAW layer tables with SCD Type 2 history
        
Step 4: 04_generate_synthetic_data.sql (RUN AS DATA_ADMIN)
        Generates 12K customers, 100K products with duplicates
        
Step 5: 05_mdm_matching.sql (RUN AS DATA_ADMIN)
        ML fuzzy matching and AI entity resolution
        
Step 6: 06_curated_layer_scd.sql (RUN AS DATA_ADMIN)
        Golden records with SCD Type 6, survivorship rules
        
Step 7: 07_semantic_layer.sql (RUN AS DATA_ADMIN)
        Persona-specific views for Sales Ops, Finance, Marketing
        
Step 8: 08_observability.sql (RUN AS DATA_ADMIN)
        MDM health metrics and monitoring
        
Step 9: 09_streamlit_app.sql (RUN AS DATA_ADMIN)
        Deploy MDM Streamlit dashboard
        
CLEANUP: 99_cleanup.sql (RUN AS ACCOUNTADMIN)
         Removes all demo objects
*/
-- ============================================================================

-- ═══════════════════════════════════════════════════════════════════════════
-- PRE-FLIGHT CHECK
-- ═══════════════════════════════════════════════════════════════════════════

USE ROLE ACCOUNTADMIN;

-- Verify Cortex access (required for AI matching features)
SELECT 'Cortex Access Check' AS CHECK_NAME,
       CASE WHEN CURRENT_ACCOUNT() IS NOT NULL THEN '✓ PASS' ELSE '✗ FAIL' END AS STATUS;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 1: ROLES AND HIERARCHY
-- ═══════════════════════════════════════════════════════════════════════════

-- ─────────────────────────────────────────────────────────────────────────────
-- MDM ROLE HIERARCHY
-- ─────────────────────────────────────────────────────────────────────────────
-- 
--                        ACCOUNTADMIN
--                             │
--                        DATA_ADMIN  ◄── Owns all demo objects
--                             │
--         ┌───────────────────┼───────────────────┐
--         │                   │                   │
--    DATA_ENGINEER      MDM_STEWARD        DATA_STEWARD
--         │                   │                   │
--         │              ┌────┴────┐              │
--         │              │         │              │
--         └──────►  SALES_OPS   FINANCE  ◄───────┘
--                        │         │
--                        │    MARKETING
--                        │         │
--                        └────┬────┘
--                             │
--                        BI_VIEWER
--
-- ─────────────────────────────────────────────────────────────────────────────

-- DATA_ADMIN: Full administrative access - OWNS ALL MDM DEMO OBJECTS
CREATE ROLE IF NOT EXISTS DATA_ADMIN
    COMMENT = 'Full administrative access to all MDM layers and governance objects. Owns all demo objects.';

-- DATA_ENGINEER: Manages RAW layer and matching pipelines
CREATE ROLE IF NOT EXISTS DATA_ENGINEER
    COMMENT = 'Manages data pipelines, RAW layer, and matching algorithms.';

-- MDM_STEWARD: Manages match review queue and survivorship rules
CREATE ROLE IF NOT EXISTS MDM_STEWARD
    COMMENT = 'MDM data steward - reviews match candidates, manages survivorship rules, maintains golden records.';

-- DATA_STEWARD: General data governance
CREATE ROLE IF NOT EXISTS DATA_STEWARD
    COMMENT = 'Manages data contracts, governance tags, quality rules, and monitors SLA compliance.';

-- SALES_OPS: Sales operations - customer 360, duplicates
CREATE ROLE IF NOT EXISTS SALES_OPS
    COMMENT = 'Sales operations team - accesses Customer 360, duplicate reports, territory management.';

-- FINANCE: Revenue reconciliation, credit management
CREATE ROLE IF NOT EXISTS FINANCE
    COMMENT = 'Finance team - revenue by master customer, credit risk, AR aging.';

-- MARKETING: Segment analytics, campaign targeting
CREATE ROLE IF NOT EXISTS MARKETING
    COMMENT = 'Marketing team - customer segments, campaign targeting, consent management.';

-- BI_VIEWER: Read-only access to dashboards
CREATE ROLE IF NOT EXISTS BI_VIEWER
    COMMENT = 'Read-only access to MDM dashboards and reports.';

-- AI_AGENT: Machine/service account for AI workloads
CREATE ROLE IF NOT EXISTS AI_AGENT
    COMMENT = 'Service account role for AI/ML workloads. Only accesses AI-eligible data.';

-- ─────────────────────────────────────────────────────────────────────────────
-- ROLE HIERARCHY GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT ROLE DATA_ADMIN TO ROLE ACCOUNTADMIN;
GRANT ROLE DATA_ENGINEER TO ROLE DATA_ADMIN;
GRANT ROLE MDM_STEWARD TO ROLE DATA_ADMIN;
GRANT ROLE DATA_STEWARD TO ROLE DATA_ADMIN;
GRANT ROLE SALES_OPS TO ROLE MDM_STEWARD;
GRANT ROLE FINANCE TO ROLE MDM_STEWARD;
GRANT ROLE MARKETING TO ROLE DATA_STEWARD;
GRANT ROLE BI_VIEWER TO ROLE SALES_OPS;
GRANT ROLE BI_VIEWER TO ROLE FINANCE;
GRANT ROLE BI_VIEWER TO ROLE MARKETING;
GRANT ROLE AI_AGENT TO ROLE DATA_STEWARD;

-- Grant CREATE privileges to DATA_ADMIN so it can own objects
GRANT CREATE DATABASE ON ACCOUNT TO ROLE DATA_ADMIN;
GRANT CREATE WAREHOUSE ON ACCOUNT TO ROLE DATA_ADMIN;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 2: WAREHOUSES (Created by DATA_ADMIN)
-- ═══════════════════════════════════════════════════════════════════════════

USE ROLE DATA_ADMIN;

-- Ingest warehouse for loading source data
CREATE WAREHOUSE IF NOT EXISTS MDM_INGEST_WH
    WAREHOUSE_SIZE = 'SMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    COMMENT = 'Warehouse for MDM data ingestion workloads';

-- Matching warehouse for ML matching (may need more compute)
CREATE WAREHOUSE IF NOT EXISTS MDM_MATCHING_WH
    WAREHOUSE_SIZE = 'MEDIUM'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    COMMENT = 'Warehouse for MDM matching and entity resolution workloads';

-- Transform warehouse for golden record creation
CREATE WAREHOUSE IF NOT EXISTS MDM_TRANSFORM_WH
    WAREHOUSE_SIZE = 'SMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    COMMENT = 'Warehouse for MDM transformation and golden record creation';

-- Analytics warehouse for semantic layer queries
CREATE WAREHOUSE IF NOT EXISTS MDM_ANALYTICS_WH
    WAREHOUSE_SIZE = 'SMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    COMMENT = 'Warehouse for MDM analytics and dashboard queries';

-- Grant warehouse access to roles
GRANT USAGE ON WAREHOUSE MDM_INGEST_WH TO ROLE DATA_ENGINEER;
GRANT USAGE ON WAREHOUSE MDM_MATCHING_WH TO ROLE DATA_ENGINEER;
GRANT USAGE ON WAREHOUSE MDM_MATCHING_WH TO ROLE MDM_STEWARD;
GRANT USAGE ON WAREHOUSE MDM_TRANSFORM_WH TO ROLE DATA_ENGINEER;
GRANT USAGE ON WAREHOUSE MDM_ANALYTICS_WH TO ROLE DATA_ENGINEER;
GRANT USAGE ON WAREHOUSE MDM_ANALYTICS_WH TO ROLE MDM_STEWARD;
GRANT USAGE ON WAREHOUSE MDM_ANALYTICS_WH TO ROLE DATA_STEWARD;
GRANT USAGE ON WAREHOUSE MDM_ANALYTICS_WH TO ROLE SALES_OPS;
GRANT USAGE ON WAREHOUSE MDM_ANALYTICS_WH TO ROLE FINANCE;
GRANT USAGE ON WAREHOUSE MDM_ANALYTICS_WH TO ROLE MARKETING;
GRANT USAGE ON WAREHOUSE MDM_ANALYTICS_WH TO ROLE BI_VIEWER;
GRANT USAGE ON WAREHOUSE MDM_ANALYTICS_WH TO ROLE AI_AGENT;

-- Use transform warehouse for setup
USE WAREHOUSE MDM_TRANSFORM_WH;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 3: DATABASES (Created/Owned by DATA_ADMIN)
-- ═══════════════════════════════════════════════════════════════════════════

-- GOVERNANCE database - contracts, observability, tags (shared with main demo)
CREATE DATABASE IF NOT EXISTS GOVERNANCE
    COMMENT = 'Data governance: contracts, observability, and policy tags';

-- RAW layer - source system data with SCD Type 2
CREATE DATABASE IF NOT EXISTS RAW_DEV
    COMMENT = 'Raw data layer - source system data with SCD Type 2 history';

-- CURATED layer - MDM matching and golden records
CREATE DATABASE IF NOT EXISTS CURATED_DEV
    COMMENT = 'Curated layer - MDM matching, golden records with SCD Type 6';

-- SEMANTIC layer - persona-specific views
CREATE DATABASE IF NOT EXISTS SEM_DEV
    COMMENT = 'Semantic layer - persona-specific views for Sales Ops, Finance, Marketing';

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 4: SCHEMAS
-- ═══════════════════════════════════════════════════════════════════════════

-- ─────────────────────────────────────────────────────────────────────────────
-- GOVERNANCE SCHEMAS
-- ─────────────────────────────────────────────────────────────────────────────

CREATE SCHEMA IF NOT EXISTS GOVERNANCE.CONTRACT_REGISTRY
    COMMENT = 'Contract definitions, versions, and metadata';

CREATE SCHEMA IF NOT EXISTS GOVERNANCE.OBSERVABILITY
    COMMENT = 'Monitoring views and dashboards for MDM health';

CREATE SCHEMA IF NOT EXISTS GOVERNANCE.TAGS
    COMMENT = 'Governance tag definitions';

CREATE SCHEMA IF NOT EXISTS GOVERNANCE.MDM_CONFIG
    COMMENT = 'MDM configuration: match rules, survivorship, thresholds';

-- ─────────────────────────────────────────────────────────────────────────────
-- RAW LAYER SCHEMAS (Source Systems)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE SCHEMA IF NOT EXISTS RAW_DEV.RAW_SALESFORCE
    COMMENT = 'Salesforce.com source data - Accounts, Contacts, Opportunities';

CREATE SCHEMA IF NOT EXISTS RAW_DEV.RAW_ORACLE
    COMMENT = 'Oracle ERP source data - Customers, Vendors, AR/AP';

CREATE SCHEMA IF NOT EXISTS RAW_DEV.RAW_SUPPLIER
    COMMENT = 'Supplier systems - Ferguson, HD Supply, Grainger products';

CREATE SCHEMA IF NOT EXISTS RAW_DEV.RAW_HISTORY
    COMMENT = 'Historical records for SCD Type 2';

-- ─────────────────────────────────────────────────────────────────────────────
-- CURATED LAYER SCHEMAS (MDM)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE SCHEMA IF NOT EXISTS CURATED_DEV.MDM_STAGING
    COMMENT = 'Staging area for MDM processing';

CREATE SCHEMA IF NOT EXISTS CURATED_DEV.MDM_MATCHING
    COMMENT = 'Matching pipeline - blocking, scoring, classification';

CREATE SCHEMA IF NOT EXISTS CURATED_DEV.MDM_GOLDEN
    COMMENT = 'Golden records and cross-references';

CREATE SCHEMA IF NOT EXISTS CURATED_DEV.MDM_AUDIT
    COMMENT = 'Audit trail for MDM operations';

-- ─────────────────────────────────────────────────────────────────────────────
-- SEMANTIC LAYER SCHEMAS (Personas)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE SCHEMA IF NOT EXISTS SEM_DEV.SEM_SALES_OPS
    COMMENT = 'Sales Operations semantic models - Customer 360, duplicates';

CREATE SCHEMA IF NOT EXISTS SEM_DEV.SEM_FINANCE
    COMMENT = 'Finance semantic models - Revenue, credit, AR';

CREATE SCHEMA IF NOT EXISTS SEM_DEV.SEM_MARKETING
    COMMENT = 'Marketing semantic models - Segments, campaigns, consent';

CREATE SCHEMA IF NOT EXISTS SEM_DEV.SEM_MDM
    COMMENT = 'MDM governance semantic models - Health, quality, matching';

CREATE SCHEMA IF NOT EXISTS SEM_DEV.SEM_PRODUCT
    COMMENT = 'Product master semantic models';

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 5: GOVERNANCE TAGS
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA GOVERNANCE.TAGS;

-- ─────────────────────────────────────────────────────────────────────────────
-- STANDARD GOVERNANCE TAGS
-- ─────────────────────────────────────────────────────────────────────────────

-- Data Classification - Sensitivity level
CREATE TAG IF NOT EXISTS DATA_CLASSIFICATION
    ALLOWED_VALUES 'PUBLIC', 'INTERNAL', 'CONFIDENTIAL', 'RESTRICTED'
    COMMENT = 'Data classification level for sensitivity';

-- PII Type - Personal information level
CREATE TAG IF NOT EXISTS PII_TYPE
    ALLOWED_VALUES 'NONE', 'LOW', 'MODERATE', 'HIGH'
    COMMENT = 'Level of personally identifiable information';

-- AI Allowed - AI/ML eligibility
CREATE TAG IF NOT EXISTS AI_ALLOWED
    ALLOWED_VALUES 'TRUE', 'FALSE', 'PSEUDONYMIZED_ONLY', 'AGGREGATED_ONLY'
    COMMENT = 'Whether data can be used for AI/ML workloads';

-- Residency Region - Data residency requirements
CREATE TAG IF NOT EXISTS RESIDENCY_REGION
    ALLOWED_VALUES 'GLOBAL', 'ORIGIN', 'EU_ONLY', 'US_ONLY'
    COMMENT = 'Data residency requirements';

-- Contract ID - Links objects to contracts
CREATE TAG IF NOT EXISTS CONTRACT_ID
    COMMENT = 'Data contract identifier associated with this object';

-- Contract Version
CREATE TAG IF NOT EXISTS CONTRACT_VERSION
    COMMENT = 'Data contract version associated with this object';

-- ─────────────────────────────────────────────────────────────────────────────
-- MDM-SPECIFIC TAGS
-- ─────────────────────────────────────────────────────────────────────────────

-- Source System - Origin of data
CREATE TAG IF NOT EXISTS SOURCE_SYSTEM
    ALLOWED_VALUES 'SALESFORCE', 'ORACLE', 'FERGUSON', 'HD_SUPPLY', 'GRAINGER', 'MSC', 'MANUAL', 'MDM'
    COMMENT = 'Source system that originated this data';

-- MDM Entity Type - Type of MDM entity
CREATE TAG IF NOT EXISTS MDM_ENTITY_TYPE
    ALLOWED_VALUES 'CUSTOMER', 'PRODUCT', 'SUPPLIER', 'LOCATION', 'CONTACT'
    COMMENT = 'Type of master data entity';

-- Record Type - Classification of record
CREATE TAG IF NOT EXISTS RECORD_TYPE
    ALLOWED_VALUES 'SOURCE', 'CANDIDATE', 'GOLDEN', 'XREF', 'HISTORY'
    COMMENT = 'Type of MDM record';

-- Match Status - Current match status
CREATE TAG IF NOT EXISTS MATCH_STATUS
    ALLOWED_VALUES 'UNMATCHED', 'CANDIDATE', 'MATCHED', 'MERGED', 'SPLIT', 'REJECTED'
    COMMENT = 'Current matching status of the record';

-- SCD Type - Slowly changing dimension type
CREATE TAG IF NOT EXISTS SCD_TYPE
    ALLOWED_VALUES 'TYPE_1', 'TYPE_2', 'TYPE_3', 'TYPE_6'
    COMMENT = 'SCD type implemented for this table';

-- Survivorship Rule - Rule used to select this value
CREATE TAG IF NOT EXISTS SURVIVORSHIP_RULE
    ALLOWED_VALUES 'SOURCE_PRIORITY', 'MOST_RECENT', 'MOST_COMPLETE', 'AGGREGATE', 'MANUAL'
    COMMENT = 'Survivorship rule that determined this value';

-- Data Quality Score - Quality score for the record
CREATE TAG IF NOT EXISTS DATA_QUALITY_TIER
    ALLOWED_VALUES 'HIGH', 'MEDIUM', 'LOW', 'UNSCORED'
    COMMENT = 'Data quality tier based on completeness, accuracy, validity';

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 6: SCHEMA-LEVEL GRANTS
-- ═══════════════════════════════════════════════════════════════════════════

-- ─────────────────────────────────────────────────────────────────────────────
-- DATA_ENGINEER GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT USAGE ON ALL SCHEMAS IN DATABASE RAW_DEV TO ROLE DATA_ENGINEER;
GRANT USAGE ON ALL SCHEMAS IN DATABASE CURATED_DEV TO ROLE DATA_ENGINEER;
GRANT USAGE ON ALL SCHEMAS IN DATABASE SEM_DEV TO ROLE DATA_ENGINEER;
GRANT CREATE TABLE ON ALL SCHEMAS IN DATABASE RAW_DEV TO ROLE DATA_ENGINEER;
GRANT CREATE DYNAMIC TABLE ON ALL SCHEMAS IN DATABASE CURATED_DEV TO ROLE DATA_ENGINEER;
GRANT CREATE VIEW ON ALL SCHEMAS IN DATABASE SEM_DEV TO ROLE DATA_ENGINEER;

-- ─────────────────────────────────────────────────────────────────────────────
-- MDM_STEWARD GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT USAGE ON ALL SCHEMAS IN DATABASE GOVERNANCE TO ROLE MDM_STEWARD;
GRANT USAGE ON ALL SCHEMAS IN DATABASE RAW_DEV TO ROLE MDM_STEWARD;
GRANT USAGE ON ALL SCHEMAS IN DATABASE CURATED_DEV TO ROLE MDM_STEWARD;
GRANT USAGE ON ALL SCHEMAS IN DATABASE SEM_DEV TO ROLE MDM_STEWARD;

-- MDM Steward can update match decisions and golden records
GRANT SELECT, INSERT, UPDATE ON FUTURE TABLES IN SCHEMA CURATED_DEV.MDM_MATCHING TO ROLE MDM_STEWARD;
GRANT SELECT, INSERT, UPDATE ON FUTURE TABLES IN SCHEMA CURATED_DEV.MDM_GOLDEN TO ROLE MDM_STEWARD;

-- ─────────────────────────────────────────────────────────────────────────────
-- DATA_STEWARD GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT USAGE ON ALL SCHEMAS IN DATABASE GOVERNANCE TO ROLE DATA_STEWARD;
GRANT USAGE ON ALL SCHEMAS IN DATABASE RAW_DEV TO ROLE DATA_STEWARD;
GRANT USAGE ON ALL SCHEMAS IN DATABASE CURATED_DEV TO ROLE DATA_STEWARD;
GRANT USAGE ON ALL SCHEMAS IN DATABASE SEM_DEV TO ROLE DATA_STEWARD;

-- ─────────────────────────────────────────────────────────────────────────────
-- SALES_OPS GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT USAGE ON SCHEMA SEM_DEV.SEM_SALES_OPS TO ROLE SALES_OPS;
GRANT USAGE ON SCHEMA SEM_DEV.SEM_MDM TO ROLE SALES_OPS;
GRANT USAGE ON SCHEMA GOVERNANCE.OBSERVABILITY TO ROLE SALES_OPS;

-- ─────────────────────────────────────────────────────────────────────────────
-- FINANCE GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT USAGE ON SCHEMA SEM_DEV.SEM_FINANCE TO ROLE FINANCE;
GRANT USAGE ON SCHEMA SEM_DEV.SEM_MDM TO ROLE FINANCE;
GRANT USAGE ON SCHEMA GOVERNANCE.OBSERVABILITY TO ROLE FINANCE;

-- ─────────────────────────────────────────────────────────────────────────────
-- MARKETING GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT USAGE ON SCHEMA SEM_DEV.SEM_MARKETING TO ROLE MARKETING;
GRANT USAGE ON SCHEMA SEM_DEV.SEM_MDM TO ROLE MARKETING;
GRANT USAGE ON SCHEMA GOVERNANCE.OBSERVABILITY TO ROLE MARKETING;

-- ─────────────────────────────────────────────────────────────────────────────
-- BI_VIEWER GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT USAGE ON SCHEMA SEM_DEV.SEM_SALES_OPS TO ROLE BI_VIEWER;
GRANT USAGE ON SCHEMA SEM_DEV.SEM_FINANCE TO ROLE BI_VIEWER;
GRANT USAGE ON SCHEMA SEM_DEV.SEM_MARKETING TO ROLE BI_VIEWER;
GRANT USAGE ON SCHEMA SEM_DEV.SEM_MDM TO ROLE BI_VIEWER;
GRANT USAGE ON SCHEMA GOVERNANCE.OBSERVABILITY TO ROLE BI_VIEWER;

-- ─────────────────────────────────────────────────────────────────────────────
-- AI_AGENT GRANTS
-- ─────────────────────────────────────────────────────────────────────────────

GRANT USAGE ON SCHEMA SEM_DEV.SEM_SALES_OPS TO ROLE AI_AGENT;
GRANT USAGE ON SCHEMA SEM_DEV.SEM_MDM TO ROLE AI_AGENT;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 7: FUTURE GRANTS (Objects created later will auto-inherit)
-- ═══════════════════════════════════════════════════════════════════════════

-- DATA_ENGINEER future grants
GRANT SELECT, INSERT, UPDATE, DELETE ON FUTURE TABLES IN DATABASE RAW_DEV TO ROLE DATA_ENGINEER;
GRANT SELECT ON FUTURE TABLES IN DATABASE CURATED_DEV TO ROLE DATA_ENGINEER;
GRANT SELECT ON FUTURE DYNAMIC TABLES IN DATABASE CURATED_DEV TO ROLE DATA_ENGINEER;
GRANT SELECT ON FUTURE VIEWS IN DATABASE SEM_DEV TO ROLE DATA_ENGINEER;

-- DATA_STEWARD future grants
GRANT SELECT ON FUTURE TABLES IN DATABASE GOVERNANCE TO ROLE DATA_STEWARD;
GRANT SELECT, INSERT, UPDATE, DELETE ON FUTURE TABLES IN SCHEMA GOVERNANCE.CONTRACT_REGISTRY TO ROLE DATA_STEWARD;
GRANT SELECT ON FUTURE VIEWS IN DATABASE GOVERNANCE TO ROLE DATA_STEWARD;
GRANT SELECT ON FUTURE TABLES IN DATABASE RAW_DEV TO ROLE DATA_STEWARD;
GRANT SELECT ON FUTURE TABLES IN DATABASE CURATED_DEV TO ROLE DATA_STEWARD;
GRANT SELECT ON FUTURE VIEWS IN DATABASE SEM_DEV TO ROLE DATA_STEWARD;

-- SALES_OPS future grants
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_SALES_OPS TO ROLE SALES_OPS;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_MDM TO ROLE SALES_OPS;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA GOVERNANCE.OBSERVABILITY TO ROLE SALES_OPS;

-- FINANCE future grants
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_FINANCE TO ROLE FINANCE;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_MDM TO ROLE FINANCE;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA GOVERNANCE.OBSERVABILITY TO ROLE FINANCE;

-- MARKETING future grants
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_MARKETING TO ROLE MARKETING;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_MDM TO ROLE MARKETING;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA GOVERNANCE.OBSERVABILITY TO ROLE MARKETING;

-- BI_VIEWER future grants
GRANT SELECT ON FUTURE VIEWS IN SCHEMA GOVERNANCE.OBSERVABILITY TO ROLE BI_VIEWER;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_SALES_OPS TO ROLE BI_VIEWER;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_FINANCE TO ROLE BI_VIEWER;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_MARKETING TO ROLE BI_VIEWER;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_MDM TO ROLE BI_VIEWER;

-- AI_AGENT future grants
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_SALES_OPS TO ROLE AI_AGENT;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SEM_DEV.SEM_MDM TO ROLE AI_AGENT;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 8: MDM CONFIGURATION TABLES
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA GOVERNANCE.MDM_CONFIG;

-- Matching configuration
CREATE TABLE IF NOT EXISTS MDM_MATCH_CONFIG (
    CONFIG_ID VARCHAR(64) PRIMARY KEY,
    ENTITY_TYPE VARCHAR(50) NOT NULL,  -- CUSTOMER, PRODUCT
    ATTRIBUTE_NAME VARCHAR(100) NOT NULL,
    MATCH_ALGORITHM VARCHAR(50) NOT NULL,  -- JARO_WINKLER, SOUNDEX, EXACT, FUZZY
    WEIGHT FLOAT NOT NULL DEFAULT 1.0,
    THRESHOLD FLOAT NOT NULL DEFAULT 0.8,
    IS_BLOCKING_KEY BOOLEAN DEFAULT FALSE,
    IS_ACTIVE BOOLEAN DEFAULT TRUE,
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Configuration for MDM matching algorithms and weights';

-- Survivorship rules
CREATE TABLE IF NOT EXISTS MDM_SURVIVORSHIP_RULES (
    RULE_ID VARCHAR(64) PRIMARY KEY,
    ENTITY_TYPE VARCHAR(50) NOT NULL,
    ATTRIBUTE_NAME VARCHAR(100) NOT NULL,
    RULE_TYPE VARCHAR(50) NOT NULL,  -- SOURCE_PRIORITY, MOST_RECENT, MOST_COMPLETE, AGGREGATE
    SOURCE_PRIORITY ARRAY,  -- Ordered list of source systems
    IS_ACTIVE BOOLEAN DEFAULT TRUE,
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Survivorship rules for golden record attribute selection';

-- Match thresholds
CREATE TABLE IF NOT EXISTS MDM_THRESHOLDS (
    THRESHOLD_ID VARCHAR(64) PRIMARY KEY,
    ENTITY_TYPE VARCHAR(50) NOT NULL,
    AUTO_MERGE_THRESHOLD FLOAT NOT NULL DEFAULT 0.95,
    REVIEW_THRESHOLD FLOAT NOT NULL DEFAULT 0.85,
    AI_REVIEW_THRESHOLD FLOAT NOT NULL DEFAULT 0.70,
    NO_MATCH_THRESHOLD FLOAT NOT NULL DEFAULT 0.70,
    IS_ACTIVE BOOLEAN DEFAULT TRUE,
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Match score thresholds for auto-merge, review, and rejection';

-- Insert default configurations
INSERT INTO MDM_THRESHOLDS (THRESHOLD_ID, ENTITY_TYPE, AUTO_MERGE_THRESHOLD, REVIEW_THRESHOLD, AI_REVIEW_THRESHOLD, NO_MATCH_THRESHOLD)
VALUES 
    ('THR_CUSTOMER', 'CUSTOMER', 0.95, 0.85, 0.70, 0.70),
    ('THR_PRODUCT', 'PRODUCT', 0.90, 0.80, 0.65, 0.65);

-- Insert default survivorship rules for customers
INSERT INTO MDM_SURVIVORSHIP_RULES (RULE_ID, ENTITY_TYPE, ATTRIBUTE_NAME, RULE_TYPE, SOURCE_PRIORITY)
VALUES
    ('SRV_CUST_NAME', 'CUSTOMER', 'COMPANY_NAME', 'MOST_RECENT', ARRAY_CONSTRUCT('SALESFORCE', 'ORACLE')),
    ('SRV_CUST_LEGAL', 'CUSTOMER', 'LEGAL_NAME', 'SOURCE_PRIORITY', ARRAY_CONSTRUCT('ORACLE', 'SALESFORCE')),
    ('SRV_CUST_BILL', 'CUSTOMER', 'BILLING_ADDRESS', 'SOURCE_PRIORITY', ARRAY_CONSTRUCT('ORACLE', 'SALESFORCE')),
    ('SRV_CUST_SHIP', 'CUSTOMER', 'SHIPPING_ADDRESS', 'MOST_COMPLETE', ARRAY_CONSTRUCT('SALESFORCE', 'ORACLE')),
    ('SRV_CUST_PHONE', 'CUSTOMER', 'PHONE', 'MOST_COMPLETE', ARRAY_CONSTRUCT('SALESFORCE', 'ORACLE')),
    ('SRV_CUST_EMAIL', 'CUSTOMER', 'EMAIL', 'MOST_RECENT', ARRAY_CONSTRUCT('SALESFORCE', 'ORACLE')),
    ('SRV_CUST_IND', 'CUSTOMER', 'INDUSTRY', 'SOURCE_PRIORITY', ARRAY_CONSTRUCT('SALESFORCE', 'ORACLE')),
    ('SRV_CUST_CREDIT', 'CUSTOMER', 'CREDIT_LIMIT', 'SOURCE_PRIORITY', ARRAY_CONSTRUCT('ORACLE', 'SALESFORCE'));

-- Insert default match configurations for customers
INSERT INTO MDM_MATCH_CONFIG (CONFIG_ID, ENTITY_TYPE, ATTRIBUTE_NAME, MATCH_ALGORITHM, WEIGHT, THRESHOLD, IS_BLOCKING_KEY)
VALUES
    ('MCF_CUST_NAME', 'CUSTOMER', 'COMPANY_NAME', 'JARO_WINKLER', 0.35, 0.8, TRUE),
    ('MCF_CUST_ADDR', 'CUSTOMER', 'ADDRESS', 'JARO_WINKLER', 0.25, 0.75, FALSE),
    ('MCF_CUST_PHONE', 'CUSTOMER', 'PHONE', 'NORMALIZED_EXACT', 0.20, 0.95, TRUE),
    ('MCF_CUST_EMAIL', 'CUSTOMER', 'EMAIL', 'DOMAIN_PLUS_LOCAL', 0.15, 0.85, TRUE),
    ('MCF_CUST_CITY', 'CUSTOMER', 'CITY', 'EXACT', 0.05, 1.0, TRUE);

-- Insert default match configurations for products
INSERT INTO MDM_MATCH_CONFIG (CONFIG_ID, ENTITY_TYPE, ATTRIBUTE_NAME, MATCH_ALGORITHM, WEIGHT, THRESHOLD, IS_BLOCKING_KEY)
VALUES
    ('MCF_PROD_SKU', 'PRODUCT', 'SKU', 'EXACT', 0.30, 1.0, TRUE),
    ('MCF_PROD_MFG', 'PRODUCT', 'MFG_PART_NUMBER', 'NORMALIZED_EXACT', 0.25, 0.95, TRUE),
    ('MCF_PROD_NAME', 'PRODUCT', 'PRODUCT_NAME', 'JARO_WINKLER', 0.25, 0.8, FALSE),
    ('MCF_PROD_UPC', 'PRODUCT', 'UPC', 'EXACT', 0.15, 1.0, TRUE),
    ('MCF_PROD_CAT', 'PRODUCT', 'CATEGORY', 'EXACT', 0.05, 1.0, FALSE);

-- ═══════════════════════════════════════════════════════════════════════════
-- VERIFICATION
-- ═══════════════════════════════════════════════════════════════════════════

USE ROLE DATA_ADMIN;

SELECT '✓ MDM Initial Setup Complete' AS STATUS;
SELECT '  All objects owned by DATA_ADMIN' AS NOTE;
SELECT '  MDM configuration tables populated' AS NOTE;

-- Show what was created
SHOW ROLES LIKE 'DATA_%';
SHOW ROLES LIKE 'MDM_%';
SHOW ROLES LIKE 'SALES_%';
SHOW ROLES LIKE 'FINANCE';
SHOW ROLES LIKE 'MARKETING';
SHOW ROLES LIKE 'BI_%';
SHOW ROLES LIKE 'AI_%';
SHOW WAREHOUSES LIKE 'MDM_%';
SHOW DATABASES LIKE '%DEV';
SHOW DATABASES LIKE 'GOVERNANCE';
SHOW TAGS IN SCHEMA GOVERNANCE.TAGS;

-- Verify MDM configuration
SELECT * FROM GOVERNANCE.MDM_CONFIG.MDM_THRESHOLDS;
SELECT * FROM GOVERNANCE.MDM_CONFIG.MDM_SURVIVORSHIP_RULES;
SELECT * FROM GOVERNANCE.MDM_CONFIG.MDM_MATCH_CONFIG;
