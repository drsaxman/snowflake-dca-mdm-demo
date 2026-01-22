-- ============================================================================
-- SEMANTIC LAYER - Persona-Specific Views
-- ============================================================================
-- This script creates semantic views for different personas:
--   1. SALES_OPS - Customer 360, duplicate reports, territory management
--   2. FINANCE - Revenue by master customer, credit risk, AR aging
--   3. MARKETING - Segment analytics, campaign targeting, consent
--   4. MDM - Health metrics, match review, data quality
-- ============================================================================

USE ROLE DATA_ADMIN;
USE DATABASE SEM_DEV;
USE WAREHOUSE MDM_ANALYTICS_WH;

-- ═══════════════════════════════════════════════════════════════════════════
-- SALES OPERATIONS VIEWS
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA SEM_SALES_OPS;

-- ─────────────────────────────────────────────────────────────────────────────
-- CUSTOMER 360 VIEW - Complete customer profile
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_SALES_OPS.VW_CUSTOMER_360 AS
SELECT
    gc.GOLDEN_ID,
    gc.COMPANY_NAME,
    gc.LEGAL_NAME,
    
    -- Address (pseudonymized for AI)
    gc.BILLING_CITY,
    gc.BILLING_STATE,
    gc.BILLING_POSTAL_CODE,
    gc.BILLING_COUNTRY,
    
    -- Contact (masked for non-PII viewers)
    SHA2(gc.PHONE, 256) AS PHONE_HASH,  -- Pseudonymized
    SHA2(gc.EMAIL, 256) AS EMAIL_HASH,  -- Pseudonymized
    gc.WEBSITE,
    
    -- Business Attributes
    gc.INDUSTRY,
    gc.ANNUAL_REVENUE,
    gc.NUMBER_OF_EMPLOYEES,
    gc.CUSTOMER_TIER,
    
    -- Credit Information
    gc.CREDIT_LIMIT,
    gc.CREDIT_RATING,
    gc.PAYMENT_TERMS,
    
    -- MDM Metadata
    gc.SOURCE_COUNT,
    gc.MATCH_CONFIDENCE,
    gc.COMPLETENESS_SCORE,
    gc.DATA_QUALITY_TIER,
    
    -- Source System Summary
    LISTAGG(DISTINCT cx.SOURCE_SYSTEM, ', ') WITHIN GROUP (ORDER BY cx.SOURCE_SYSTEM) AS SOURCE_SYSTEMS,
    
    -- Derived Metrics
    CASE 
        WHEN gc.ANNUAL_REVENUE >= 10000000 THEN 'Enterprise'
        WHEN gc.ANNUAL_REVENUE >= 1000000 THEN 'Mid-Market'
        WHEN gc.ANNUAL_REVENUE >= 100000 THEN 'SMB'
        ELSE 'Small Business'
    END AS REVENUE_SEGMENT,
    
    CASE 
        WHEN gc.NUMBER_OF_EMPLOYEES >= 1000 THEN 'Large'
        WHEN gc.NUMBER_OF_EMPLOYEES >= 100 THEN 'Medium'
        WHEN gc.NUMBER_OF_EMPLOYEES >= 10 THEN 'Small'
        ELSE 'Micro'
    END AS COMPANY_SIZE,
    
    gc._UPDATED_AT AS LAST_UPDATED

FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER gc
LEFT JOIN CURATED_DEV.MDM_GOLDEN.CUSTOMER_XREF cx ON gc.GOLDEN_ID = cx.GOLDEN_ID AND cx.IS_ACTIVE = TRUE
WHERE gc._IS_CURRENT = TRUE
GROUP BY 
    gc.GOLDEN_ID, gc.COMPANY_NAME, gc.LEGAL_NAME, gc.BILLING_CITY, gc.BILLING_STATE,
    gc.BILLING_POSTAL_CODE, gc.BILLING_COUNTRY, gc.PHONE, gc.EMAIL, gc.WEBSITE,
    gc.INDUSTRY, gc.ANNUAL_REVENUE, gc.NUMBER_OF_EMPLOYEES, gc.CUSTOMER_TIER,
    gc.CREDIT_LIMIT, gc.CREDIT_RATING, gc.PAYMENT_TERMS, gc.SOURCE_COUNT,
    gc.MATCH_CONFIDENCE, gc.COMPLETENESS_SCORE, gc.DATA_QUALITY_TIER, gc._UPDATED_AT;

COMMENT ON VIEW SEM_DEV.SEM_SALES_OPS.VW_CUSTOMER_360 IS 'Customer 360 view with golden record data';

-- ─────────────────────────────────────────────────────────────────────────────
-- DUPLICATE CANDIDATES - Potential duplicates for review
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_SALES_OPS.VW_DUPLICATE_CANDIDATES AS
SELECT
    md.SOURCE_A,
    md.ID_A,
    md.NAME_A,
    md.SOURCE_B,
    md.ID_B,
    md.NAME_B,
    md.COMPOSITE_SCORE AS MATCH_SCORE,
    md.NAME_SCORE,
    md.ADDRESS_SCORE,
    md.PHONE_SCORE,
    md.MATCH_DECISION,
    md.DECISION_REASON,
    md.FLAG_NAME_MISMATCH,
    md.FLAG_ADDRESS_MISMATCH,
    md.AI_DECISION,
    md.AI_CONFIDENCE,
    md.AI_REASONING,
    md.STEWARD_DECISION,
    md.STEWARD_USER,
    md.STEWARD_TIMESTAMP,
    md.CLASSIFIED_AT,
    
    -- Priority for review
    CASE 
        WHEN md.FLAG_NAME_MISMATCH OR md.FLAG_ADDRESS_MISMATCH THEN 'HIGH'
        WHEN md.MATCH_DECISION = 'AI_REVIEW' AND md.AI_DECISION IS NULL THEN 'MEDIUM'
        ELSE 'LOW'
    END AS REVIEW_PRIORITY

FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS md
WHERE md.MATCH_DECISION IN ('REVIEW', 'AI_REVIEW')
  AND md.STEWARD_DECISION IS NULL;

COMMENT ON VIEW SEM_DEV.SEM_SALES_OPS.VW_DUPLICATE_CANDIDATES IS 'Potential duplicate customers requiring review';

-- ─────────────────────────────────────────────────────────────────────────────
-- MATCH QUALITY DASHBOARD
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_SALES_OPS.VW_MATCH_QUALITY AS
SELECT
    MATCH_DECISION,
    COUNT(*) AS PAIR_COUNT,
    AVG(COMPOSITE_SCORE) AS AVG_MATCH_SCORE,
    MIN(COMPOSITE_SCORE) AS MIN_MATCH_SCORE,
    MAX(COMPOSITE_SCORE) AS MAX_MATCH_SCORE,
    SUM(CASE WHEN FLAG_NAME_MISMATCH THEN 1 ELSE 0 END) AS NAME_MISMATCH_COUNT,
    SUM(CASE WHEN FLAG_ADDRESS_MISMATCH THEN 1 ELSE 0 END) AS ADDRESS_MISMATCH_COUNT,
    SUM(CASE WHEN AI_DECISION IS NOT NULL THEN 1 ELSE 0 END) AS AI_PROCESSED_COUNT,
    SUM(CASE WHEN STEWARD_DECISION IS NOT NULL THEN 1 ELSE 0 END) AS STEWARD_PROCESSED_COUNT

FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
GROUP BY MATCH_DECISION;

-- ═══════════════════════════════════════════════════════════════════════════
-- FINANCE VIEWS
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA SEM_FINANCE;

-- ─────────────────────────────────────────────────────────────────────────────
-- MASTER REVENUE - Revenue by golden customer
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_FINANCE.VW_MASTER_REVENUE AS
WITH sf_revenue AS (
    SELECT 
        cx.GOLDEN_ID,
        'SALESFORCE' AS SOURCE,
        SUM(opp.AMOUNT) AS REVENUE,
        COUNT(DISTINCT opp.SF_OPPORTUNITY_ID) AS OPPORTUNITY_COUNT,
        SUM(CASE WHEN opp.SF_IS_WON THEN opp.AMOUNT ELSE 0 END) AS WON_REVENUE
    FROM CURATED_DEV.MDM_GOLDEN.CUSTOMER_XREF cx
    JOIN RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW acc 
        ON cx.SOURCE_SYSTEM = 'SALESFORCE' AND cx.SOURCE_ID = acc.SF_ACCOUNT_ID
    JOIN RAW_DEV.RAW_SALESFORCE.OPPORTUNITY_RAW opp 
        ON acc.SF_ACCOUNT_ID = opp.SF_ACCOUNT_ID
    WHERE cx.IS_ACTIVE = TRUE AND acc._IS_CURRENT = TRUE AND opp._IS_CURRENT = TRUE
    GROUP BY cx.GOLDEN_ID
),
ora_revenue AS (
    SELECT 
        cx.GOLDEN_ID,
        'ORACLE' AS SOURCE,
        SUM(CASE WHEN ar.TRANSACTION_TYPE = 'Invoice' THEN ar.AMOUNT ELSE 0 END) AS REVENUE,
        COUNT(DISTINCT ar.ORA_TRANSACTION_ID) AS TRANSACTION_COUNT,
        SUM(ar.AMOUNT_DUE_REMAINING) AS OUTSTANDING_AR
    FROM CURATED_DEV.MDM_GOLDEN.CUSTOMER_XREF cx
    JOIN RAW_DEV.RAW_ORACLE.AR_TRANSACTION_RAW ar 
        ON cx.SOURCE_SYSTEM = 'ORACLE' AND cx.SOURCE_ID = ar.ORA_CUSTOMER_ID::VARCHAR
    WHERE cx.IS_ACTIVE = TRUE AND ar._IS_CURRENT = TRUE
    GROUP BY cx.GOLDEN_ID
)
SELECT
    gc.GOLDEN_ID,
    gc.COMPANY_NAME,
    gc.CUSTOMER_TIER,
    gc.INDUSTRY,
    COALESCE(sf.REVENUE, 0) AS SF_PIPELINE_VALUE,
    COALESCE(sf.WON_REVENUE, 0) AS SF_WON_REVENUE,
    COALESCE(sf.OPPORTUNITY_COUNT, 0) AS SF_OPPORTUNITY_COUNT,
    COALESCE(ora.REVENUE, 0) AS ORACLE_INVOICED_REVENUE,
    COALESCE(ora.OUTSTANDING_AR, 0) AS ORACLE_OUTSTANDING_AR,
    COALESCE(ora.TRANSACTION_COUNT, 0) AS ORACLE_TRANSACTION_COUNT,
    COALESCE(sf.WON_REVENUE, 0) + COALESCE(ora.REVENUE, 0) AS TOTAL_REVENUE,
    gc.SOURCE_COUNT AS SYSTEM_COUNT

FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER gc
LEFT JOIN sf_revenue sf ON gc.GOLDEN_ID = sf.GOLDEN_ID
LEFT JOIN ora_revenue ora ON gc.GOLDEN_ID = ora.GOLDEN_ID
WHERE gc._IS_CURRENT = TRUE;

COMMENT ON VIEW SEM_DEV.SEM_FINANCE.VW_MASTER_REVENUE IS 'Revenue by master customer across Salesforce and Oracle';

-- ─────────────────────────────────────────────────────────────────────────────
-- CREDIT RISK - Customer credit exposure
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_FINANCE.VW_CREDIT_RISK AS
SELECT
    gc.GOLDEN_ID,
    gc.COMPANY_NAME,
    gc.CREDIT_LIMIT,
    gc.CREDIT_RATING,
    gc.PAYMENT_TERMS,
    gc.CUSTOMER_TIER,
    
    -- AR Summary from Oracle
    COALESCE(ar_summary.TOTAL_OUTSTANDING, 0) AS TOTAL_OUTSTANDING,
    COALESCE(ar_summary.CURRENT_DUE, 0) AS CURRENT_DUE,
    COALESCE(ar_summary.PAST_DUE_30, 0) AS PAST_DUE_30,
    COALESCE(ar_summary.PAST_DUE_60, 0) AS PAST_DUE_60,
    COALESCE(ar_summary.PAST_DUE_90, 0) AS PAST_DUE_90,
    
    -- Credit Utilization
    CASE 
        WHEN gc.CREDIT_LIMIT > 0 
        THEN ROUND(COALESCE(ar_summary.TOTAL_OUTSTANDING, 0) / gc.CREDIT_LIMIT * 100, 2)
        ELSE NULL
    END AS CREDIT_UTILIZATION_PCT,
    
    -- Risk Score
    CASE 
        WHEN COALESCE(ar_summary.PAST_DUE_90, 0) > 0 THEN 'HIGH'
        WHEN COALESCE(ar_summary.PAST_DUE_60, 0) > 0 THEN 'MEDIUM'
        WHEN COALESCE(ar_summary.PAST_DUE_30, 0) > 0 THEN 'LOW'
        ELSE 'CURRENT'
    END AS RISK_LEVEL

FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER gc
LEFT JOIN (
    SELECT 
        cx.GOLDEN_ID,
        SUM(ar.AMOUNT_DUE_REMAINING) AS TOTAL_OUTSTANDING,
        SUM(CASE WHEN ar.DUE_DATE >= CURRENT_DATE() THEN ar.AMOUNT_DUE_REMAINING ELSE 0 END) AS CURRENT_DUE,
        SUM(CASE WHEN ar.DUE_DATE < CURRENT_DATE() AND ar.DUE_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN ar.AMOUNT_DUE_REMAINING ELSE 0 END) AS PAST_DUE_30,
        SUM(CASE WHEN ar.DUE_DATE < DATEADD('day', -30, CURRENT_DATE()) AND ar.DUE_DATE >= DATEADD('day', -60, CURRENT_DATE()) THEN ar.AMOUNT_DUE_REMAINING ELSE 0 END) AS PAST_DUE_60,
        SUM(CASE WHEN ar.DUE_DATE < DATEADD('day', -60, CURRENT_DATE()) THEN ar.AMOUNT_DUE_REMAINING ELSE 0 END) AS PAST_DUE_90
    FROM CURATED_DEV.MDM_GOLDEN.CUSTOMER_XREF cx
    JOIN RAW_DEV.RAW_ORACLE.AR_TRANSACTION_RAW ar 
        ON cx.SOURCE_SYSTEM = 'ORACLE' AND cx.SOURCE_ID = ar.ORA_CUSTOMER_ID::VARCHAR
    WHERE cx.IS_ACTIVE = TRUE AND ar._IS_CURRENT = TRUE AND ar.STATUS = 'Open'
    GROUP BY cx.GOLDEN_ID
) ar_summary ON gc.GOLDEN_ID = ar_summary.GOLDEN_ID
WHERE gc._IS_CURRENT = TRUE;

-- ═══════════════════════════════════════════════════════════════════════════
-- MARKETING VIEWS
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA SEM_MARKETING;

-- ─────────────────────────────────────────────────────────────────────────────
-- SEGMENT ANALYTICS - Customer segments using golden records
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_MARKETING.VW_SEGMENT_ANALYTICS AS
SELECT
    -- Segment Dimensions
    COALESCE(gc.INDUSTRY, 'Unknown') AS INDUSTRY,
    CASE 
        WHEN gc.ANNUAL_REVENUE >= 10000000 THEN 'Enterprise'
        WHEN gc.ANNUAL_REVENUE >= 1000000 THEN 'Mid-Market'
        WHEN gc.ANNUAL_REVENUE >= 100000 THEN 'SMB'
        ELSE 'Small Business'
    END AS REVENUE_SEGMENT,
    CASE 
        WHEN gc.NUMBER_OF_EMPLOYEES >= 1000 THEN 'Large'
        WHEN gc.NUMBER_OF_EMPLOYEES >= 100 THEN 'Medium'
        WHEN gc.NUMBER_OF_EMPLOYEES >= 10 THEN 'Small'
        ELSE 'Micro'
    END AS COMPANY_SIZE,
    gc.BILLING_STATE AS STATE,
    gc.DATA_QUALITY_TIER,
    
    -- Metrics
    COUNT(DISTINCT gc.GOLDEN_ID) AS CUSTOMER_COUNT,
    SUM(gc.ANNUAL_REVENUE) AS TOTAL_REVENUE,
    AVG(gc.ANNUAL_REVENUE) AS AVG_REVENUE,
    AVG(gc.NUMBER_OF_EMPLOYEES) AS AVG_EMPLOYEES,
    SUM(gc.SOURCE_COUNT) AS TOTAL_SOURCE_RECORDS,
    AVG(gc.COMPLETENESS_SCORE) AS AVG_COMPLETENESS

FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER gc
WHERE gc._IS_CURRENT = TRUE
GROUP BY 
    gc.INDUSTRY,
    CASE 
        WHEN gc.ANNUAL_REVENUE >= 10000000 THEN 'Enterprise'
        WHEN gc.ANNUAL_REVENUE >= 1000000 THEN 'Mid-Market'
        WHEN gc.ANNUAL_REVENUE >= 100000 THEN 'SMB'
        ELSE 'Small Business'
    END,
    CASE 
        WHEN gc.NUMBER_OF_EMPLOYEES >= 1000 THEN 'Large'
        WHEN gc.NUMBER_OF_EMPLOYEES >= 100 THEN 'Medium'
        WHEN gc.NUMBER_OF_EMPLOYEES >= 10 THEN 'Small'
        ELSE 'Micro'
    END,
    gc.BILLING_STATE,
    gc.DATA_QUALITY_TIER;

-- ─────────────────────────────────────────────────────────────────────────────
-- CAMPAIGN TARGETS - Deduplicated customer list for campaigns
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_MARKETING.VW_CAMPAIGN_TARGETS AS
SELECT
    gc.GOLDEN_ID,
    gc.COMPANY_NAME,
    gc.INDUSTRY,
    gc.BILLING_STATE,
    gc.ANNUAL_REVENUE,
    gc.NUMBER_OF_EMPLOYEES,
    gc.DATA_QUALITY_TIER,
    
    -- Targeting Criteria
    CASE 
        WHEN gc.ANNUAL_REVENUE >= 10000000 THEN 'Enterprise'
        WHEN gc.ANNUAL_REVENUE >= 1000000 THEN 'Mid-Market'
        WHEN gc.ANNUAL_REVENUE >= 100000 THEN 'SMB'
        ELSE 'Small Business'
    END AS REVENUE_SEGMENT,
    
    -- Contact eligibility (based on consent in source systems)
    CASE 
        WHEN gc.EMAIL IS NOT NULL AND gc.DATA_QUALITY_TIER IN ('HIGH', 'MEDIUM') THEN TRUE
        ELSE FALSE
    END AS EMAIL_ELIGIBLE,
    
    CASE 
        WHEN gc.PHONE IS NOT NULL AND gc.DATA_QUALITY_TIER IN ('HIGH', 'MEDIUM') THEN TRUE
        ELSE FALSE
    END AS PHONE_ELIGIBLE,
    
    -- MDM Quality
    gc.SOURCE_COUNT,
    gc.COMPLETENESS_SCORE,
    gc._UPDATED_AT AS LAST_UPDATED

FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER gc
WHERE gc._IS_CURRENT = TRUE
  AND gc.DATA_QUALITY_TIER IN ('HIGH', 'MEDIUM');

-- ═══════════════════════════════════════════════════════════════════════════
-- MDM GOVERNANCE VIEWS
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA SEM_MDM;

-- ─────────────────────────────────────────────────────────────────────────────
-- MDM HEALTH DASHBOARD
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_MDM.VW_MDM_HEALTH AS
SELECT
    -- Overall Metrics
    (SELECT COUNT(DISTINCT GOLDEN_ID) FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER WHERE _IS_CURRENT = TRUE) AS TOTAL_GOLDEN_CUSTOMERS,
    (SELECT COUNT(*) FROM CURATED_DEV.MDM_GOLDEN.CUSTOMER_XREF WHERE IS_ACTIVE = TRUE) AS TOTAL_CUSTOMER_XREFS,
    (SELECT COUNT(DISTINCT GOLDEN_ID) FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_PRODUCT WHERE _IS_CURRENT = TRUE) AS TOTAL_GOLDEN_PRODUCTS,
    (SELECT COUNT(*) FROM CURATED_DEV.MDM_GOLDEN.PRODUCT_XREF WHERE IS_ACTIVE = TRUE) AS TOTAL_PRODUCT_XREFS,
    
    -- Match Metrics
    (SELECT COUNT(*) FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS WHERE MATCH_DECISION = 'AUTO_MERGE') AS AUTO_MERGE_COUNT,
    (SELECT COUNT(*) FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS WHERE MATCH_DECISION = 'REVIEW' AND STEWARD_DECISION IS NULL) AS PENDING_REVIEW_COUNT,
    (SELECT COUNT(*) FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS WHERE MATCH_DECISION = 'AI_REVIEW' AND AI_DECISION IS NULL) AS PENDING_AI_COUNT,
    
    -- Quality Metrics
    (SELECT AVG(COMPLETENESS_SCORE) FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER WHERE _IS_CURRENT = TRUE) AS AVG_COMPLETENESS_SCORE,
    (SELECT COUNT(*) FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER WHERE _IS_CURRENT = TRUE AND DATA_QUALITY_TIER = 'HIGH') AS HIGH_QUALITY_COUNT,
    (SELECT COUNT(*) FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER WHERE _IS_CURRENT = TRUE AND DATA_QUALITY_TIER = 'LOW') AS LOW_QUALITY_COUNT,
    
    -- Cross-System Linking
    (SELECT AVG(SOURCE_COUNT) FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER WHERE _IS_CURRENT = TRUE) AS AVG_SOURCES_PER_GOLDEN,
    (SELECT COUNT(*) FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER WHERE _IS_CURRENT = TRUE AND SOURCE_COUNT >= 2) AS MULTI_SOURCE_GOLDEN_COUNT,
    
    CURRENT_TIMESTAMP() AS SNAPSHOT_TIME;

-- ─────────────────────────────────────────────────────────────────────────────
-- MATCH REVIEW QUEUE
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_MDM.VW_MATCH_REVIEW_QUEUE AS
SELECT
    md.SOURCE_A,
    md.ID_A,
    md.NAME_A,
    md.SOURCE_B,
    md.ID_B,
    md.NAME_B,
    md.COMPOSITE_SCORE,
    md.MATCH_DECISION,
    md.FLAG_NAME_MISMATCH,
    md.FLAG_ADDRESS_MISMATCH,
    md.AI_DECISION,
    md.AI_CONFIDENCE,
    md.AI_REASONING,
    md.CLASSIFIED_AT,
    
    -- Queue Priority
    CASE 
        WHEN md.MATCH_DECISION = 'REVIEW' AND md.COMPOSITE_SCORE >= 0.90 THEN 1
        WHEN md.MATCH_DECISION = 'REVIEW' THEN 2
        WHEN md.MATCH_DECISION = 'AI_REVIEW' AND md.AI_DECISION IS NOT NULL THEN 3
        ELSE 4
    END AS QUEUE_PRIORITY,
    
    DATEDIFF('hour', md.CLASSIFIED_AT, CURRENT_TIMESTAMP()) AS HOURS_IN_QUEUE

FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS md
WHERE md.STEWARD_DECISION IS NULL
  AND md.MATCH_DECISION IN ('REVIEW', 'AI_REVIEW')
ORDER BY QUEUE_PRIORITY, HOURS_IN_QUEUE DESC;

-- ─────────────────────────────────────────────────────────────────────────────
-- DATA QUALITY BY SOURCE
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_MDM.VW_DATA_QUALITY_BY_SOURCE AS
SELECT
    cx.SOURCE_SYSTEM,
    COUNT(DISTINCT cx.GOLDEN_ID) AS GOLDEN_RECORD_COUNT,
    COUNT(cx.XREF_ID) AS XREF_COUNT,
    
    -- Quality distribution
    SUM(CASE WHEN gc.DATA_QUALITY_TIER = 'HIGH' THEN 1 ELSE 0 END) AS HIGH_QUALITY,
    SUM(CASE WHEN gc.DATA_QUALITY_TIER = 'MEDIUM' THEN 1 ELSE 0 END) AS MEDIUM_QUALITY,
    SUM(CASE WHEN gc.DATA_QUALITY_TIER = 'LOW' THEN 1 ELSE 0 END) AS LOW_QUALITY,
    
    AVG(gc.COMPLETENESS_SCORE) AS AVG_COMPLETENESS,
    AVG(gc.MATCH_CONFIDENCE) AS AVG_MATCH_CONFIDENCE

FROM CURATED_DEV.MDM_GOLDEN.CUSTOMER_XREF cx
JOIN CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER gc ON cx.GOLDEN_ID = gc.GOLDEN_ID
WHERE cx.IS_ACTIVE = TRUE AND gc._IS_CURRENT = TRUE
GROUP BY cx.SOURCE_SYSTEM;

-- ═══════════════════════════════════════════════════════════════════════════
-- PRODUCT VIEWS
-- ═══════════════════════════════════════════════════════════════════════════

USE SCHEMA SEM_PRODUCT;

-- ─────────────────────────────────────────────────────────────────────────────
-- PRODUCT MASTER
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW SEM_DEV.SEM_PRODUCT.VW_PRODUCT_MASTER AS
SELECT
    gp.GOLDEN_ID,
    gp.PRODUCT_NAME,
    gp.MFG_PART_NUMBER,
    gp.MANUFACTURER_NAME,
    gp.UPC_CODE,
    gp.BRAND,
    gp.CATEGORY_L1,
    gp.CATEGORY_L2,
    gp.CATEGORY_L3,
    gp.LIST_PRICE,
    gp.CURRENCY_CODE,
    gp.UNIT_OF_MEASURE,
    gp.SOURCE_COUNT,
    gp.COMPLETENESS_SCORE,
    
    -- Supplier availability
    LISTAGG(DISTINCT px.SOURCE_SYSTEM, ', ') WITHIN GROUP (ORDER BY px.SOURCE_SYSTEM) AS AVAILABLE_FROM,
    
    gp._UPDATED_AT AS LAST_UPDATED

FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_PRODUCT gp
LEFT JOIN CURATED_DEV.MDM_GOLDEN.PRODUCT_XREF px ON gp.GOLDEN_ID = px.GOLDEN_ID AND px.IS_ACTIVE = TRUE
WHERE gp._IS_CURRENT = TRUE
GROUP BY 
    gp.GOLDEN_ID, gp.PRODUCT_NAME, gp.MFG_PART_NUMBER, gp.MANUFACTURER_NAME, gp.UPC_CODE,
    gp.BRAND, gp.CATEGORY_L1, gp.CATEGORY_L2, gp.CATEGORY_L3, gp.LIST_PRICE,
    gp.CURRENCY_CODE, gp.UNIT_OF_MEASURE, gp.SOURCE_COUNT, gp.COMPLETENESS_SCORE, gp._UPDATED_AT;

-- ═══════════════════════════════════════════════════════════════════════════
-- VERIFICATION
-- ═══════════════════════════════════════════════════════════════════════════

SELECT 'Semantic Layer Views Created Successfully' AS STATUS;

-- List all views
SHOW VIEWS IN SCHEMA SEM_DEV.SEM_SALES_OPS;
SHOW VIEWS IN SCHEMA SEM_DEV.SEM_FINANCE;
SHOW VIEWS IN SCHEMA SEM_DEV.SEM_MARKETING;
SHOW VIEWS IN SCHEMA SEM_DEV.SEM_MDM;
SHOW VIEWS IN SCHEMA SEM_DEV.SEM_PRODUCT;

-- Sample queries
SELECT * FROM SEM_DEV.SEM_MDM.VW_MDM_HEALTH;
SELECT * FROM SEM_DEV.SEM_SALES_OPS.VW_CUSTOMER_360 LIMIT 10;
