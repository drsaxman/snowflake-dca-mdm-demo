-- ============================================================================
-- MDM OBSERVABILITY - Monitoring and Metrics
-- ============================================================================
-- This script creates observability infrastructure:
--   1. MDM health metrics and KPIs
--   2. Match quality trending
--   3. Data quality scorecards
--   4. Alerting for MDM issues
--   5. Contract compliance monitoring
-- ============================================================================

USE ROLE DATA_ADMIN;
USE DATABASE GOVERNANCE;
USE SCHEMA OBSERVABILITY;
USE WAREHOUSE MDM_ANALYTICS_WH;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 1: MDM METRICS TABLES
-- ═══════════════════════════════════════════════════════════════════════════

-- MDM Health Snapshot (for trending)
CREATE TABLE IF NOT EXISTS GOVERNANCE.OBSERVABILITY.MDM_HEALTH_SNAPSHOTS (
    SNAPSHOT_ID         VARCHAR(36) PRIMARY KEY DEFAULT UUID_STRING(),
    SNAPSHOT_TIME       TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    
    -- Customer MDM Metrics
    TOTAL_SOURCE_CUSTOMERS NUMBER,
    TOTAL_GOLDEN_CUSTOMERS NUMBER,
    MATCH_RATE_PCT      FLOAT,
    AUTO_MERGE_RATE_PCT FLOAT,
    PENDING_REVIEW_COUNT NUMBER,
    AVG_MATCH_CONFIDENCE FLOAT,
    
    -- Product MDM Metrics
    TOTAL_SOURCE_PRODUCTS NUMBER,
    TOTAL_GOLDEN_PRODUCTS NUMBER,
    PRODUCT_MATCH_RATE_PCT FLOAT,
    
    -- Quality Metrics
    AVG_COMPLETENESS_SCORE FLOAT,
    HIGH_QUALITY_PCT    FLOAT,
    LOW_QUALITY_PCT     FLOAT,
    
    -- Cross-System Linking
    MULTI_SOURCE_RATE_PCT FLOAT,
    AVG_SOURCES_PER_GOLDEN FLOAT
);

-- Match Decision Audit Trail
CREATE TABLE IF NOT EXISTS GOVERNANCE.OBSERVABILITY.MATCH_DECISION_AUDIT (
    AUDIT_ID            VARCHAR(36) PRIMARY KEY DEFAULT UUID_STRING(),
    AUDIT_TIME          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    
    -- Match Details
    SOURCE_A            VARCHAR(20),
    ID_A                VARCHAR(64),
    SOURCE_B            VARCHAR(20),
    ID_B                VARCHAR(64),
    MATCH_SCORE         FLOAT,
    
    -- Decision
    DECISION_TYPE       VARCHAR(20),  -- AUTO, MANUAL, AI
    DECISION_VALUE      VARCHAR(20),  -- MERGE, SPLIT, REJECT
    DECISION_BY         VARCHAR(100),
    DECISION_REASON     VARCHAR(1000),
    
    -- Outcome
    GOLDEN_ID           VARCHAR(36)
);

-- Data Quality Alerts
CREATE TABLE IF NOT EXISTS GOVERNANCE.OBSERVABILITY.MDM_ALERTS (
    ALERT_ID            VARCHAR(36) PRIMARY KEY DEFAULT UUID_STRING(),
    ALERT_TIME          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    ALERT_TYPE          VARCHAR(50) NOT NULL,
    ALERT_SEVERITY      VARCHAR(20) NOT NULL,  -- INFO, WARNING, ERROR, CRITICAL
    ALERT_SOURCE        VARCHAR(50),
    ALERT_MESSAGE       VARCHAR(1000),
    ALERT_DETAILS       VARIANT,
    IS_RESOLVED         BOOLEAN DEFAULT FALSE,
    RESOLVED_AT         TIMESTAMP_NTZ,
    RESOLVED_BY         VARCHAR(100)
);

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 2: MDM DASHBOARD VIEWS
-- ═══════════════════════════════════════════════════════════════════════════

-- ─────────────────────────────────────────────────────────────────────────────
-- DASHBOARD KPIs
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW GOVERNANCE.OBSERVABILITY.VW_MDM_DASHBOARD_KPIS AS
WITH customer_stats AS (
    SELECT 
        COUNT(DISTINCT SOURCE_ID) AS total_source_records
    FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_BLOCKING_KEYS
),
golden_stats AS (
    SELECT 
        COUNT(*) AS total_golden,
        AVG(COMPLETENESS_SCORE) AS avg_completeness,
        AVG(MATCH_CONFIDENCE) AS avg_confidence,
        SUM(CASE WHEN DATA_QUALITY_TIER = 'HIGH' THEN 1 ELSE 0 END)::FLOAT / COUNT(*) AS high_quality_pct,
        SUM(CASE WHEN SOURCE_COUNT >= 2 THEN 1 ELSE 0 END)::FLOAT / COUNT(*) AS multi_source_pct,
        AVG(SOURCE_COUNT) AS avg_sources
    FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER
    WHERE _IS_CURRENT = TRUE
),
match_stats AS (
    SELECT 
        COUNT(*) AS total_matches,
        SUM(CASE WHEN MATCH_DECISION = 'AUTO_MERGE' THEN 1 ELSE 0 END) AS auto_merge_count,
        SUM(CASE WHEN MATCH_DECISION IN ('REVIEW', 'AI_REVIEW') AND STEWARD_DECISION IS NULL THEN 1 ELSE 0 END) AS pending_count
    FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
)
SELECT
    -- Customer MDM KPIs
    cs.total_source_records AS TOTAL_SOURCE_CUSTOMERS,
    gs.total_golden AS TOTAL_GOLDEN_CUSTOMERS,
    ROUND((gs.total_golden::FLOAT / NULLIF(cs.total_source_records, 0)) * 100, 2) AS MATCH_RATE_PCT,
    ROUND((ms.auto_merge_count::FLOAT / NULLIF(ms.total_matches, 0)) * 100, 2) AS AUTO_MERGE_RATE_PCT,
    ms.pending_count AS PENDING_REVIEWS,
    
    -- Quality KPIs
    ROUND(gs.avg_completeness * 100, 2) AS AVG_COMPLETENESS_PCT,
    ROUND(gs.avg_confidence * 100, 2) AS AVG_MATCH_CONFIDENCE_PCT,
    ROUND(gs.high_quality_pct * 100, 2) AS HIGH_QUALITY_PCT,
    ROUND(gs.multi_source_pct * 100, 2) AS MULTI_SOURCE_PCT,
    ROUND(gs.avg_sources, 2) AS AVG_SOURCES_PER_GOLDEN,
    
    -- Health Status
    CASE 
        WHEN gs.avg_completeness >= 0.8 AND gs.high_quality_pct >= 0.7 THEN 'HEALTHY'
        WHEN gs.avg_completeness >= 0.6 AND gs.high_quality_pct >= 0.5 THEN 'WARNING'
        ELSE 'CRITICAL'
    END AS MDM_HEALTH_STATUS,
    
    CURRENT_TIMESTAMP() AS SNAPSHOT_TIME

FROM customer_stats cs
CROSS JOIN golden_stats gs
CROSS JOIN match_stats ms;

-- ─────────────────────────────────────────────────────────────────────────────
-- MATCH QUALITY TRENDING
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW GOVERNANCE.OBSERVABILITY.VW_MATCH_QUALITY_TREND AS
SELECT
    DATE_TRUNC('day', CLASSIFIED_AT) AS TREND_DATE,
    MATCH_DECISION,
    COUNT(*) AS DECISION_COUNT,
    AVG(COMPOSITE_SCORE) AS AVG_MATCH_SCORE,
    SUM(CASE WHEN STEWARD_DECISION = 'MERGE' THEN 1 ELSE 0 END) AS STEWARD_MERGES,
    SUM(CASE WHEN STEWARD_DECISION = 'REJECT' THEN 1 ELSE 0 END) AS STEWARD_REJECTS,
    SUM(CASE WHEN AI_DECISION = TRUE THEN 1 ELSE 0 END) AS AI_MATCH_COUNT,
    SUM(CASE WHEN AI_DECISION = FALSE THEN 1 ELSE 0 END) AS AI_NO_MATCH_COUNT
FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
GROUP BY DATE_TRUNC('day', CLASSIFIED_AT), MATCH_DECISION
ORDER BY TREND_DATE DESC, MATCH_DECISION;

-- ─────────────────────────────────────────────────────────────────────────────
-- DATA QUALITY SCORECARD
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW GOVERNANCE.OBSERVABILITY.VW_DATA_QUALITY_SCORECARD AS
SELECT
    'CUSTOMER' AS ENTITY_TYPE,
    COUNT(*) AS TOTAL_RECORDS,
    
    -- Completeness Scores
    AVG(CASE WHEN COMPANY_NAME IS NOT NULL THEN 1 ELSE 0 END) AS NAME_COMPLETENESS,
    AVG(CASE WHEN BILLING_STREET IS NOT NULL THEN 1 ELSE 0 END) AS ADDRESS_COMPLETENESS,
    AVG(CASE WHEN PHONE IS NOT NULL THEN 1 ELSE 0 END) AS PHONE_COMPLETENESS,
    AVG(CASE WHEN EMAIL IS NOT NULL THEN 1 ELSE 0 END) AS EMAIL_COMPLETENESS,
    AVG(CASE WHEN INDUSTRY IS NOT NULL THEN 1 ELSE 0 END) AS INDUSTRY_COMPLETENESS,
    AVG(COMPLETENESS_SCORE) AS OVERALL_COMPLETENESS,
    
    -- Quality Distribution
    SUM(CASE WHEN DATA_QUALITY_TIER = 'HIGH' THEN 1 ELSE 0 END) AS HIGH_QUALITY_COUNT,
    SUM(CASE WHEN DATA_QUALITY_TIER = 'MEDIUM' THEN 1 ELSE 0 END) AS MEDIUM_QUALITY_COUNT,
    SUM(CASE WHEN DATA_QUALITY_TIER = 'LOW' THEN 1 ELSE 0 END) AS LOW_QUALITY_COUNT,
    
    -- Multi-Source Linkage
    SUM(CASE WHEN SOURCE_COUNT >= 2 THEN 1 ELSE 0 END) AS MULTI_SOURCE_COUNT,
    AVG(SOURCE_COUNT) AS AVG_SOURCE_COUNT

FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER
WHERE _IS_CURRENT = TRUE

UNION ALL

SELECT
    'PRODUCT' AS ENTITY_TYPE,
    COUNT(*) AS TOTAL_RECORDS,
    
    AVG(CASE WHEN PRODUCT_NAME IS NOT NULL THEN 1 ELSE 0 END) AS NAME_COMPLETENESS,
    AVG(CASE WHEN MFG_PART_NUMBER IS NOT NULL THEN 1 ELSE 0 END) AS ADDRESS_COMPLETENESS,
    AVG(CASE WHEN UPC_CODE IS NOT NULL THEN 1 ELSE 0 END) AS PHONE_COMPLETENESS,
    AVG(CASE WHEN MANUFACTURER_NAME IS NOT NULL THEN 1 ELSE 0 END) AS EMAIL_COMPLETENESS,
    AVG(CASE WHEN CATEGORY_L1 IS NOT NULL THEN 1 ELSE 0 END) AS INDUSTRY_COMPLETENESS,
    AVG(COMPLETENESS_SCORE) AS OVERALL_COMPLETENESS,
    
    0 AS HIGH_QUALITY_COUNT,
    0 AS MEDIUM_QUALITY_COUNT,
    0 AS LOW_QUALITY_COUNT,
    
    SUM(CASE WHEN SOURCE_COUNT >= 2 THEN 1 ELSE 0 END) AS MULTI_SOURCE_COUNT,
    AVG(SOURCE_COUNT) AS AVG_SOURCE_COUNT

FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_PRODUCT
WHERE _IS_CURRENT = TRUE;

-- ─────────────────────────────────────────────────────────────────────────────
-- ACTIVE ALERTS
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW GOVERNANCE.OBSERVABILITY.VW_ACTIVE_ALERTS AS
SELECT
    ALERT_ID,
    ALERT_TIME,
    ALERT_TYPE,
    ALERT_SEVERITY,
    ALERT_SOURCE,
    ALERT_MESSAGE,
    DATEDIFF('hour', ALERT_TIME, CURRENT_TIMESTAMP()) AS HOURS_OPEN
FROM GOVERNANCE.OBSERVABILITY.MDM_ALERTS
WHERE IS_RESOLVED = FALSE
ORDER BY 
    CASE ALERT_SEVERITY 
        WHEN 'CRITICAL' THEN 1 
        WHEN 'ERROR' THEN 2 
        WHEN 'WARNING' THEN 3 
        ELSE 4 
    END,
    ALERT_TIME DESC;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 3: ALERT GENERATION PROCEDURES
-- ═══════════════════════════════════════════════════════════════════════════

-- Procedure to check MDM health and generate alerts
CREATE OR REPLACE PROCEDURE GOVERNANCE.OBSERVABILITY.CHECK_MDM_HEALTH()
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
DECLARE
    pending_reviews INT;
    avg_completeness FLOAT;
    low_quality_pct FLOAT;
    alert_count INT := 0;
BEGIN
    -- Check pending reviews
    SELECT COUNT(*) INTO pending_reviews
    FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
    WHERE MATCH_DECISION IN ('REVIEW', 'AI_REVIEW') AND STEWARD_DECISION IS NULL;
    
    IF (pending_reviews > 500) THEN
        INSERT INTO GOVERNANCE.OBSERVABILITY.MDM_ALERTS (ALERT_TYPE, ALERT_SEVERITY, ALERT_SOURCE, ALERT_MESSAGE)
        VALUES ('HIGH_REVIEW_BACKLOG', 'WARNING', 'MDM_MATCHING', 
                'Review queue has ' || pending_reviews || ' pending items (threshold: 500)');
        alert_count := alert_count + 1;
    END IF;
    
    -- Check data quality
    SELECT AVG(COMPLETENESS_SCORE), 
           SUM(CASE WHEN DATA_QUALITY_TIER = 'LOW' THEN 1 ELSE 0 END)::FLOAT / COUNT(*)
    INTO avg_completeness, low_quality_pct
    FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER
    WHERE _IS_CURRENT = TRUE;
    
    IF (avg_completeness < 0.6) THEN
        INSERT INTO GOVERNANCE.OBSERVABILITY.MDM_ALERTS (ALERT_TYPE, ALERT_SEVERITY, ALERT_SOURCE, ALERT_MESSAGE)
        VALUES ('LOW_COMPLETENESS', 'ERROR', 'MDM_QUALITY', 
                'Average completeness score is ' || ROUND(avg_completeness * 100, 2) || '% (threshold: 60%)');
        alert_count := alert_count + 1;
    END IF;
    
    IF (low_quality_pct > 0.3) THEN
        INSERT INTO GOVERNANCE.OBSERVABILITY.MDM_ALERTS (ALERT_TYPE, ALERT_SEVERITY, ALERT_SOURCE, ALERT_MESSAGE)
        VALUES ('HIGH_LOW_QUALITY_RATE', 'WARNING', 'MDM_QUALITY', 
                ROUND(low_quality_pct * 100, 2) || '% of records are low quality (threshold: 30%)');
        alert_count := alert_count + 1;
    END IF;
    
    -- Take health snapshot
    INSERT INTO GOVERNANCE.OBSERVABILITY.MDM_HEALTH_SNAPSHOTS (
        TOTAL_SOURCE_CUSTOMERS,
        TOTAL_GOLDEN_CUSTOMERS,
        PENDING_REVIEW_COUNT,
        AVG_COMPLETENESS_SCORE
    )
    SELECT
        (SELECT COUNT(DISTINCT SOURCE_ID) FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_BLOCKING_KEYS),
        (SELECT COUNT(*) FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER WHERE _IS_CURRENT = TRUE),
        pending_reviews,
        avg_completeness;
    
    RETURN 'Health check complete. ' || alert_count || ' alerts generated.';
END;
$$;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 4: CONTRACT COMPLIANCE
-- ═══════════════════════════════════════════════════════════════════════════

-- Contract compliance for MDM entities
CREATE OR REPLACE VIEW GOVERNANCE.OBSERVABILITY.VW_MDM_CONTRACT_COMPLIANCE AS
SELECT
    'mdm_golden_customer_v1' AS CONTRACT_ID,
    'GOLDEN_CUSTOMER' AS OBJECT_NAME,
    COUNT(*) AS RECORD_COUNT,
    AVG(COMPLETENESS_SCORE) AS AVG_COMPLETENESS,
    SUM(CASE WHEN DATA_QUALITY_TIER = 'HIGH' THEN 1 ELSE 0 END)::FLOAT / COUNT(*) AS HIGH_QUALITY_RATE,
    CASE 
        WHEN AVG(COMPLETENESS_SCORE) >= 0.8 AND SUM(CASE WHEN DATA_QUALITY_TIER = 'HIGH' THEN 1 ELSE 0 END)::FLOAT / COUNT(*) >= 0.7 
        THEN 'COMPLIANT'
        ELSE 'NON_COMPLIANT'
    END AS COMPLIANCE_STATUS,
    CURRENT_TIMESTAMP() AS CHECKED_AT
FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_CUSTOMER
WHERE _IS_CURRENT = TRUE

UNION ALL

SELECT
    'mdm_golden_product_v1' AS CONTRACT_ID,
    'GOLDEN_PRODUCT' AS OBJECT_NAME,
    COUNT(*) AS RECORD_COUNT,
    AVG(COMPLETENESS_SCORE) AS AVG_COMPLETENESS,
    0.8 AS HIGH_QUALITY_RATE,  -- Products don't have quality tier
    CASE 
        WHEN AVG(COMPLETENESS_SCORE) >= 0.7 THEN 'COMPLIANT'
        ELSE 'NON_COMPLIANT'
    END AS COMPLIANCE_STATUS,
    CURRENT_TIMESTAMP() AS CHECKED_AT
FROM CURATED_DEV.MDM_GOLDEN.GOLDEN_PRODUCT
WHERE _IS_CURRENT = TRUE;

-- ═══════════════════════════════════════════════════════════════════════════
-- VERIFICATION
-- ═══════════════════════════════════════════════════════════════════════════

SELECT 'Observability Layer Complete' AS STATUS;

-- View dashboard KPIs
SELECT * FROM GOVERNANCE.OBSERVABILITY.VW_MDM_DASHBOARD_KPIS;

-- View quality scorecard
SELECT * FROM GOVERNANCE.OBSERVABILITY.VW_DATA_QUALITY_SCORECARD;

-- View contract compliance
SELECT * FROM GOVERNANCE.OBSERVABILITY.VW_MDM_CONTRACT_COMPLIANCE;
