-- ============================================================================
-- STREAMLIT APP DEPLOYMENT
-- ============================================================================
-- This script deploys the MDM Streamlit application to Snowflake
-- ============================================================================

USE ROLE DATA_ADMIN;
USE DATABASE SEM_DEV;
USE SCHEMA SEM_MDM;
USE WAREHOUSE MDM_ANALYTICS_WH;

-- ═══════════════════════════════════════════════════════════════════════════
-- CREATE STAGE FOR STREAMLIT FILES
-- ═══════════════════════════════════════════════════════════════════════════

CREATE STAGE IF NOT EXISTS SEM_DEV.SEM_MDM.STREAMLIT_STAGE
    DIRECTORY = (ENABLE = TRUE)
    COMMENT = 'Stage for MDM Streamlit application files';

-- ═══════════════════════════════════════════════════════════════════════════
-- CREATE STREAMLIT APPLICATION
-- ═══════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE STREAMLIT SEM_DEV.SEM_MDM.MDM_DASHBOARD
    ROOT_LOCATION = '@SEM_DEV.SEM_MDM.STREAMLIT_STAGE'
    MAIN_FILE = '/mdm_app.py'
    QUERY_WAREHOUSE = MDM_ANALYTICS_WH
    COMMENT = 'MDM Dashboard - Master Data Management monitoring and review';

-- ═══════════════════════════════════════════════════════════════════════════
-- GRANT ACCESS TO ROLES
-- ═══════════════════════════════════════════════════════════════════════════

GRANT USAGE ON STREAMLIT SEM_DEV.SEM_MDM.MDM_DASHBOARD TO ROLE MDM_STEWARD;
GRANT USAGE ON STREAMLIT SEM_DEV.SEM_MDM.MDM_DASHBOARD TO ROLE SALES_OPS;
GRANT USAGE ON STREAMLIT SEM_DEV.SEM_MDM.MDM_DASHBOARD TO ROLE FINANCE;
GRANT USAGE ON STREAMLIT SEM_DEV.SEM_MDM.MDM_DASHBOARD TO ROLE MARKETING;
GRANT USAGE ON STREAMLIT SEM_DEV.SEM_MDM.MDM_DASHBOARD TO ROLE DATA_STEWARD;
GRANT USAGE ON STREAMLIT SEM_DEV.SEM_MDM.MDM_DASHBOARD TO ROLE BI_VIEWER;

-- ═══════════════════════════════════════════════════════════════════════════
-- UPLOAD INSTRUCTIONS
-- ═══════════════════════════════════════════════════════════════════════════

/*
After running this script, upload the Streamlit app file:

Method 1: SnowSQL
-----------------
PUT file://streamlit/mdm_app.py @SEM_DEV.SEM_MDM.STREAMLIT_STAGE AUTO_COMPRESS=FALSE OVERWRITE=TRUE;

Method 2: Snowsight UI
----------------------
1. Navigate to Data → SEM_DEV → SEM_MDM → Stages → STREAMLIT_STAGE
2. Click "Upload Files"
3. Select streamlit/mdm_app.py
4. Upload

Access the app:
---------------
Navigate to: Projects → Streamlit → MDM_DASHBOARD

Or via URL: https://<account>.snowflakecomputing.app/SEM_DEV.SEM_MDM.MDM_DASHBOARD
*/

SELECT 'Streamlit App Deployment Script Complete' AS STATUS;
SELECT 'Upload mdm_app.py to @SEM_DEV.SEM_MDM.STREAMLIT_STAGE' AS NEXT_STEP;
