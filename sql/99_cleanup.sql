-- ============================================================================
-- MDM DEMO CLEANUP - Reset All Objects
-- ============================================================================
-- This script removes ALL MDM demo objects
-- RUN AS: ACCOUNTADMIN
-- 
-- WARNING: This will delete all data and objects created by the demo!
-- ============================================================================

USE ROLE ACCOUNTADMIN;

-- ═══════════════════════════════════════════════════════════════════════════
-- DROP STREAMLIT APP
-- ═══════════════════════════════════════════════════════════════════════════

DROP STREAMLIT IF EXISTS SEM_DEV.SEM_MDM.MDM_DASHBOARD;

-- ═══════════════════════════════════════════════════════════════════════════
-- DROP DATABASES
-- ═══════════════════════════════════════════════════════════════════════════

DROP DATABASE IF EXISTS RAW_DEV;
DROP DATABASE IF EXISTS CURATED_DEV;
DROP DATABASE IF EXISTS SEM_DEV;
DROP DATABASE IF EXISTS GOVERNANCE;

-- ═══════════════════════════════════════════════════════════════════════════
-- DROP WAREHOUSES
-- ═══════════════════════════════════════════════════════════════════════════

DROP WAREHOUSE IF EXISTS MDM_INGEST_WH;
DROP WAREHOUSE IF EXISTS MDM_MATCHING_WH;
DROP WAREHOUSE IF EXISTS MDM_TRANSFORM_WH;
DROP WAREHOUSE IF EXISTS MDM_ANALYTICS_WH;

-- ═══════════════════════════════════════════════════════════════════════════
-- DROP ROLES (in reverse hierarchy order)
-- ═══════════════════════════════════════════════════════════════════════════

DROP ROLE IF EXISTS BI_VIEWER;
DROP ROLE IF EXISTS MARKETING;
DROP ROLE IF EXISTS FINANCE;
DROP ROLE IF EXISTS SALES_OPS;
DROP ROLE IF EXISTS AI_AGENT;
DROP ROLE IF EXISTS DATA_ANALYST;
DROP ROLE IF EXISTS PII_VIEWER;
DROP ROLE IF EXISTS DATA_STEWARD;
DROP ROLE IF EXISTS MDM_STEWARD;
DROP ROLE IF EXISTS DATA_ENGINEER;
DROP ROLE IF EXISTS DATA_ADMIN;

-- ═══════════════════════════════════════════════════════════════════════════
-- VERIFICATION
-- ═══════════════════════════════════════════════════════════════════════════

SELECT 'MDM Demo Cleanup Complete' AS STATUS;
SELECT 'All demo objects have been removed' AS NOTE;

-- Verify cleanup
SHOW DATABASES LIKE '%DEV';
SHOW DATABASES LIKE 'GOVERNANCE';
SHOW WAREHOUSES LIKE 'MDM_%';
SHOW ROLES LIKE 'DATA_%';
SHOW ROLES LIKE 'MDM_%';
SHOW ROLES LIKE 'SALES_%';
