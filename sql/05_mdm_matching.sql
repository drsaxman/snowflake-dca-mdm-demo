-- ============================================================================
-- MDM MATCHING - ML Fuzzy Match and AI Entity Resolution
-- ============================================================================
-- This script implements the MDM matching pipeline:
--   1. BLOCKING - Reduce comparison space with blocking keys
--   2. SIMILARITY SCORING - ML fuzzy matching algorithms
--   3. CLASSIFICATION - Score thresholds for auto-merge vs review
--   4. AI RESOLUTION - Cortex LLM for complex cases
--   5. MATCH GROUPS - Transitive closure for grouped entities
-- ============================================================================

USE ROLE DATA_ADMIN;
USE DATABASE CURATED_DEV;
USE SCHEMA MDM_MATCHING;
USE WAREHOUSE MDM_MATCHING_WH;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 1: MATCHING UTILITY FUNCTIONS
-- ═══════════════════════════════════════════════════════════════════════════

-- Jaro-Winkler similarity function (approximation using SQL)
CREATE OR REPLACE FUNCTION JARO_WINKLER_SIMILARITY(S1 VARCHAR, S2 VARCHAR)
RETURNS FLOAT
LANGUAGE SQL
AS
$$
    CASE 
        WHEN S1 IS NULL OR S2 IS NULL THEN 0
        WHEN S1 = S2 THEN 1.0
        WHEN LENGTH(S1) = 0 OR LENGTH(S2) = 0 THEN 0
        ELSE
            -- Simplified Jaro-Winkler approximation using edit distance
            1.0 - (EDITDISTANCE(UPPER(S1), UPPER(S2))::FLOAT / GREATEST(LENGTH(S1), LENGTH(S2)))
    END
$$;

-- Normalize company name for comparison
CREATE OR REPLACE FUNCTION NORMALIZE_COMPANY_NAME(NAME VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    UPPER(
        REGEXP_REPLACE(
            REGEXP_REPLACE(
                REGEXP_REPLACE(
                    REGEXP_REPLACE(
                        REGEXP_REPLACE(
                            REGEXP_REPLACE(NAME, 
                                '\\b(INC|INCORPORATED|CORP|CORPORATION|LLC|LTD|LIMITED|CO|COMPANY|GROUP|HOLDINGS)\\b\\.?', ''),
                            '\\b(THE|A|AN)\\b', ''),
                        '[^A-Z0-9 ]', ''),
                    '\\s+', ' '),
                '^\\s+|\\s+$', ''),
            '\\s+', ' ')
    )
$$;

-- Normalize phone number (extract digits only)
CREATE OR REPLACE FUNCTION NORMALIZE_PHONE(PHONE VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    REGEXP_REPLACE(PHONE, '[^0-9]', '')
$$;

-- Normalize address for comparison
CREATE OR REPLACE FUNCTION NORMALIZE_ADDRESS(ADDR VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    UPPER(
        REGEXP_REPLACE(
            REGEXP_REPLACE(
                REGEXP_REPLACE(
                    REGEXP_REPLACE(
                        REGEXP_REPLACE(
                            REGEXP_REPLACE(ADDR,
                                '\\bSTREET\\b', 'ST'),
                            '\\bAVENUE\\b', 'AVE'),
                        '\\bBOULEVARD\\b', 'BLVD'),
                    '\\bDRIVE\\b', 'DR'),
                '\\bROAD\\b', 'RD'),
            '[^A-Z0-9 ]', '')
    )
$$;

-- Extract email domain
CREATE OR REPLACE FUNCTION EXTRACT_EMAIL_DOMAIN(EMAIL VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    LOWER(SPLIT_PART(EMAIL, '@', 2))
$$;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 2: BLOCKING KEYS TABLE
-- ═══════════════════════════════════════════════════════════════════════════

-- Combined view of all customer sources with blocking keys
CREATE OR REPLACE TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_BLOCKING_KEYS AS
SELECT
    'SALESFORCE' AS SOURCE_SYSTEM,
    SF_ACCOUNT_ID AS SOURCE_ID,
    ACCOUNT_NAME AS ORIGINAL_NAME,
    NORMALIZE_COMPANY_NAME(ACCOUNT_NAME) AS NORMALIZED_NAME,
    BILLING_STREET AS ORIGINAL_ADDRESS,
    NORMALIZE_ADDRESS(BILLING_STREET) AS NORMALIZED_ADDRESS,
    BILLING_CITY AS CITY,
    BILLING_STATE AS STATE,
    BILLING_POSTAL_CODE AS POSTAL_CODE,
    PHONE AS ORIGINAL_PHONE,
    NORMALIZE_PHONE(PHONE) AS NORMALIZED_PHONE,
    NULL AS EMAIL,
    NULL AS EMAIL_DOMAIN,
    
    -- Blocking Keys (for reducing comparison space)
    SUBSTR(NORMALIZE_COMPANY_NAME(ACCOUNT_NAME), 1, 3) AS NAME_BLOCK,
    SUBSTR(BILLING_POSTAL_CODE, 1, 3) AS POSTAL_BLOCK,
    SUBSTR(NORMALIZE_PHONE(PHONE), 1, 3) AS PHONE_BLOCK,
    
    _LOADED_AT,
    _IS_CURRENT
FROM RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW
WHERE _IS_CURRENT = TRUE

UNION ALL

SELECT
    'ORACLE' AS SOURCE_SYSTEM,
    ORA_CUSTOMER_ID::VARCHAR AS SOURCE_ID,
    CUSTOMER_NAME AS ORIGINAL_NAME,
    NORMALIZE_COMPANY_NAME(CUSTOMER_NAME) AS NORMALIZED_NAME,
    ADDRESS_LINE_1 AS ORIGINAL_ADDRESS,
    NORMALIZE_ADDRESS(ADDRESS_LINE_1) AS NORMALIZED_ADDRESS,
    CITY,
    STATE,
    POSTAL_CODE,
    PHONE_NUMBER AS ORIGINAL_PHONE,
    NORMALIZE_PHONE(PHONE_NUMBER) AS NORMALIZED_PHONE,
    EMAIL_ADDRESS AS EMAIL,
    EXTRACT_EMAIL_DOMAIN(EMAIL_ADDRESS) AS EMAIL_DOMAIN,
    
    -- Blocking Keys
    SUBSTR(NORMALIZE_COMPANY_NAME(CUSTOMER_NAME), 1, 3) AS NAME_BLOCK,
    SUBSTR(POSTAL_CODE, 1, 3) AS POSTAL_BLOCK,
    SUBSTR(NORMALIZE_PHONE(PHONE_NUMBER), 1, 3) AS PHONE_BLOCK,
    
    _LOADED_AT,
    _IS_CURRENT
FROM RAW_DEV.RAW_ORACLE.CUSTOMER_RAW
WHERE _IS_CURRENT = TRUE;

-- Apply tags
ALTER TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_BLOCKING_KEYS
    SET TAG GOVERNANCE.TAGS.RECORD_TYPE = 'CANDIDATE',
            GOVERNANCE.TAGS.MDM_ENTITY_TYPE = 'CUSTOMER';

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 3: CANDIDATE PAIR GENERATION (Using Blocking)
-- ═══════════════════════════════════════════════════════════════════════════

-- Generate candidate pairs using blocking keys
CREATE OR REPLACE TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_CANDIDATE_PAIRS AS
SELECT DISTINCT
    a.SOURCE_SYSTEM AS SOURCE_A,
    a.SOURCE_ID AS ID_A,
    a.ORIGINAL_NAME AS NAME_A,
    a.NORMALIZED_NAME AS NORM_NAME_A,
    a.NORMALIZED_ADDRESS AS NORM_ADDR_A,
    a.CITY AS CITY_A,
    a.STATE AS STATE_A,
    a.NORMALIZED_PHONE AS NORM_PHONE_A,
    a.EMAIL_DOMAIN AS EMAIL_DOMAIN_A,
    
    b.SOURCE_SYSTEM AS SOURCE_B,
    b.SOURCE_ID AS ID_B,
    b.ORIGINAL_NAME AS NAME_B,
    b.NORMALIZED_NAME AS NORM_NAME_B,
    b.NORMALIZED_ADDRESS AS NORM_ADDR_B,
    b.CITY AS CITY_B,
    b.STATE AS STATE_B,
    b.NORMALIZED_PHONE AS NORM_PHONE_B,
    b.EMAIL_DOMAIN AS EMAIL_DOMAIN_B,
    
    -- Which blocking key matched
    CASE 
        WHEN a.NAME_BLOCK = b.NAME_BLOCK THEN 'NAME'
        WHEN a.POSTAL_BLOCK = b.POSTAL_BLOCK THEN 'POSTAL'
        WHEN a.PHONE_BLOCK = b.PHONE_BLOCK THEN 'PHONE'
        ELSE 'OTHER'
    END AS BLOCK_MATCH_TYPE
    
FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_BLOCKING_KEYS a
JOIN CURATED_DEV.MDM_MATCHING.CUSTOMER_BLOCKING_KEYS b
    ON (
        -- Match on blocking keys to reduce comparisons
        a.NAME_BLOCK = b.NAME_BLOCK 
        OR a.POSTAL_BLOCK = b.POSTAL_BLOCK
        OR (a.PHONE_BLOCK = b.PHONE_BLOCK AND a.PHONE_BLOCK IS NOT NULL AND LENGTH(a.PHONE_BLOCK) >= 3)
    )
WHERE 
    -- Avoid self-matches and duplicate pairs
    (a.SOURCE_SYSTEM < b.SOURCE_SYSTEM) 
    OR (a.SOURCE_SYSTEM = b.SOURCE_SYSTEM AND a.SOURCE_ID < b.SOURCE_ID);

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 4: SIMILARITY SCORING
-- ═══════════════════════════════════════════════════════════════════════════

-- Calculate similarity scores for all candidate pairs
CREATE OR REPLACE TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_SCORES AS
SELECT
    SOURCE_A,
    ID_A,
    NAME_A,
    SOURCE_B,
    ID_B,
    NAME_B,
    BLOCK_MATCH_TYPE,
    
    -- Individual attribute scores
    JARO_WINKLER_SIMILARITY(NORM_NAME_A, NORM_NAME_B) AS NAME_SCORE,
    JARO_WINKLER_SIMILARITY(NORM_ADDR_A, NORM_ADDR_B) AS ADDRESS_SCORE,
    
    CASE 
        WHEN NORM_PHONE_A IS NOT NULL AND NORM_PHONE_B IS NOT NULL 
             AND LENGTH(NORM_PHONE_A) >= 10 AND LENGTH(NORM_PHONE_B) >= 10
        THEN 
            CASE WHEN NORM_PHONE_A = NORM_PHONE_B THEN 1.0
                 WHEN RIGHT(NORM_PHONE_A, 10) = RIGHT(NORM_PHONE_B, 10) THEN 0.95
                 ELSE 0.0
            END
        ELSE NULL
    END AS PHONE_SCORE,
    
    CASE 
        WHEN EMAIL_DOMAIN_A IS NOT NULL AND EMAIL_DOMAIN_B IS NOT NULL
        THEN CASE WHEN EMAIL_DOMAIN_A = EMAIL_DOMAIN_B THEN 1.0 ELSE 0.5 END
        ELSE NULL
    END AS EMAIL_DOMAIN_SCORE,
    
    CASE WHEN CITY_A = CITY_B THEN 1.0 WHEN CITY_A IS NULL OR CITY_B IS NULL THEN NULL ELSE 0.0 END AS CITY_SCORE,
    CASE WHEN STATE_A = STATE_B THEN 1.0 WHEN STATE_A IS NULL OR STATE_B IS NULL THEN NULL ELSE 0.0 END AS STATE_SCORE,
    
    -- Weighted composite score (using configured weights)
    (
        (0.35 * JARO_WINKLER_SIMILARITY(NORM_NAME_A, NORM_NAME_B)) +
        (0.25 * COALESCE(JARO_WINKLER_SIMILARITY(NORM_ADDR_A, NORM_ADDR_B), 0)) +
        (0.20 * COALESCE(
            CASE 
                WHEN NORM_PHONE_A IS NOT NULL AND NORM_PHONE_B IS NOT NULL 
                     AND LENGTH(NORM_PHONE_A) >= 10 AND LENGTH(NORM_PHONE_B) >= 10
                THEN CASE WHEN RIGHT(NORM_PHONE_A, 10) = RIGHT(NORM_PHONE_B, 10) THEN 1.0 ELSE 0.0 END
                ELSE 0
            END, 0)) +
        (0.15 * COALESCE(
            CASE WHEN EMAIL_DOMAIN_A = EMAIL_DOMAIN_B THEN 1.0 ELSE 0.0 END, 0)) +
        (0.05 * COALESCE(CASE WHEN CITY_A = CITY_B AND STATE_A = STATE_B THEN 1.0 ELSE 0.0 END, 0))
    ) AS COMPOSITE_SCORE,
    
    CURRENT_TIMESTAMP() AS SCORED_AT

FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_CANDIDATE_PAIRS;

-- Apply tags
ALTER TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_SCORES
    SET TAG GOVERNANCE.TAGS.RECORD_TYPE = 'CANDIDATE',
            GOVERNANCE.TAGS.MDM_ENTITY_TYPE = 'CUSTOMER';

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 5: MATCH CLASSIFICATION
-- ═══════════════════════════════════════════════════════════════════════════

-- Classify matches based on score thresholds
CREATE OR REPLACE TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS AS
SELECT
    ms.*,
    
    -- Classification based on thresholds from MDM_CONFIG
    CASE 
        WHEN COMPOSITE_SCORE >= 0.95 THEN 'AUTO_MERGE'
        WHEN COMPOSITE_SCORE >= 0.85 THEN 'REVIEW'
        WHEN COMPOSITE_SCORE >= 0.70 THEN 'AI_REVIEW'
        ELSE 'NO_MATCH'
    END AS MATCH_DECISION,
    
    -- Decision explanation
    CASE 
        WHEN COMPOSITE_SCORE >= 0.95 THEN 'High confidence match - automatic merge'
        WHEN COMPOSITE_SCORE >= 0.85 THEN 'Medium confidence - requires steward review'
        WHEN COMPOSITE_SCORE >= 0.70 THEN 'Lower confidence - AI classification recommended'
        ELSE 'Below threshold - no match'
    END AS DECISION_REASON,
    
    -- Flags for review
    CASE WHEN NAME_SCORE < 0.7 AND PHONE_SCORE = 1.0 THEN TRUE ELSE FALSE END AS FLAG_NAME_MISMATCH,
    CASE WHEN ADDRESS_SCORE < 0.6 AND STATE_SCORE = 1.0 THEN TRUE ELSE FALSE END AS FLAG_ADDRESS_MISMATCH,
    
    NULL AS AI_DECISION,
    NULL AS AI_CONFIDENCE,
    NULL AS AI_REASONING,
    NULL AS STEWARD_DECISION,
    NULL AS STEWARD_USER,
    NULL AS STEWARD_TIMESTAMP,
    
    CURRENT_TIMESTAMP() AS CLASSIFIED_AT

FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_SCORES ms
WHERE COMPOSITE_SCORE >= 0.70;  -- Only keep potential matches

-- Apply tags
ALTER TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
    SET TAG GOVERNANCE.TAGS.RECORD_TYPE = 'CANDIDATE',
            GOVERNANCE.TAGS.MATCH_STATUS = 'CANDIDATE';

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 6: AI ENTITY RESOLUTION (Using Cortex)
-- ═══════════════════════════════════════════════════════════════════════════

-- Stored procedure to run AI classification on AI_REVIEW candidates
CREATE OR REPLACE PROCEDURE CURATED_DEV.MDM_MATCHING.RUN_AI_ENTITY_RESOLUTION()
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
DECLARE
    processed_count INT;
BEGIN
    -- Update AI_REVIEW records with Cortex LLM classification
    UPDATE CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
    SET 
        AI_DECISION = PARSE_JSON(
            SNOWFLAKE.CORTEX.COMPLETE(
                'llama3.1-70b',
                CONCAT(
                    'You are an MDM expert. Determine if these two customer records represent the same company. ',
                    'Return JSON only: {"match": true/false, "confidence": 0.0-1.0, "reasoning": "brief explanation"}. ',
                    'Record A: Company="', NAME_A, '", Address="', COALESCE(NORM_ADDR_A, 'N/A'), '", ',
                    'City="', COALESCE(CITY_A, 'N/A'), '", State="', COALESCE(STATE_A, 'N/A'), '". ',
                    'Record B: Company="', NAME_B, '", Address="', COALESCE(NORM_ADDR_B, 'N/A'), '", ',
                    'City="', COALESCE(CITY_B, 'N/A'), '", State="', COALESCE(STATE_B, 'N/A'), '". ',
                    'Consider subsidiaries, name changes, and abbreviations as potential matches.'
                )
            )
        ):match::BOOLEAN,
        AI_CONFIDENCE = PARSE_JSON(
            SNOWFLAKE.CORTEX.COMPLETE(
                'llama3.1-70b',
                CONCAT(
                    'You are an MDM expert. Determine if these two customer records represent the same company. ',
                    'Return JSON only: {"match": true/false, "confidence": 0.0-1.0, "reasoning": "brief explanation"}. ',
                    'Record A: Company="', NAME_A, '". Record B: Company="', NAME_B, '".'
                )
            )
        ):confidence::FLOAT,
        AI_REASONING = PARSE_JSON(
            SNOWFLAKE.CORTEX.COMPLETE(
                'llama3.1-70b',
                CONCAT(
                    'You are an MDM expert. Determine if these two customer records represent the same company. ',
                    'Return JSON only: {"match": true/false, "confidence": 0.0-1.0, "reasoning": "brief explanation"}. ',
                    'Record A: Company="', NAME_A, '". Record B: Company="', NAME_B, '".'
                )
            )
        ):reasoning::VARCHAR
    WHERE MATCH_DECISION = 'AI_REVIEW'
      AND AI_DECISION IS NULL
    LIMIT 100;  -- Process in batches to manage Cortex API usage
    
    SELECT COUNT(*) INTO processed_count 
    FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS 
    WHERE MATCH_DECISION = 'AI_REVIEW' AND AI_DECISION IS NOT NULL;
    
    RETURN 'Processed ' || processed_count || ' AI review candidates';
END;
$$;

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 7: MATCH GROUPS (Transitive Closure)
-- ═══════════════════════════════════════════════════════════════════════════

-- Create match groups using transitive closure
-- If A matches B and B matches C, then {A, B, C} form a group
CREATE OR REPLACE TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_GROUPS AS
WITH RECURSIVE match_edges AS (
    -- Start with all confirmed matches
    SELECT 
        SOURCE_A, ID_A, SOURCE_B, ID_B, COMPOSITE_SCORE
    FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
    WHERE MATCH_DECISION = 'AUTO_MERGE'
       OR (MATCH_DECISION = 'REVIEW' AND STEWARD_DECISION = 'MERGE')
       OR (MATCH_DECISION = 'AI_REVIEW' AND AI_DECISION = TRUE AND AI_CONFIDENCE >= 0.8)
),
-- Assign initial group IDs
initial_groups AS (
    SELECT 
        SOURCE_A AS SOURCE_SYSTEM,
        ID_A AS SOURCE_ID,
        ROW_NUMBER() OVER (ORDER BY SOURCE_A, ID_A) AS GROUP_ID
    FROM match_edges
    UNION
    SELECT 
        SOURCE_B AS SOURCE_SYSTEM,
        ID_B AS SOURCE_ID,
        ROW_NUMBER() OVER (ORDER BY SOURCE_B, ID_B) + 1000000 AS GROUP_ID
    FROM match_edges
),
-- Propagate minimum group ID through edges
group_propagation AS (
    SELECT 
        ig.SOURCE_SYSTEM,
        ig.SOURCE_ID,
        LEAST(ig.GROUP_ID, COALESCE(me.GROUP_ID, ig.GROUP_ID)) AS GROUP_ID
    FROM initial_groups ig
    LEFT JOIN (
        SELECT SOURCE_A, ID_A, MIN(GROUP_ID) AS GROUP_ID
        FROM (
            SELECT me.SOURCE_A, me.ID_A, ig.GROUP_ID
            FROM match_edges me
            JOIN initial_groups ig ON me.SOURCE_B = ig.SOURCE_SYSTEM AND me.ID_B = ig.SOURCE_ID
        )
        GROUP BY SOURCE_A, ID_A
    ) me ON ig.SOURCE_SYSTEM = me.SOURCE_A AND ig.SOURCE_ID = me.ID_A
)
SELECT 
    'G' || LPAD(DENSE_RANK() OVER (ORDER BY MIN(GROUP_ID))::VARCHAR, 10, '0') AS MATCH_GROUP_ID,
    gp.SOURCE_SYSTEM,
    gp.SOURCE_ID,
    bk.ORIGINAL_NAME,
    bk.ORIGINAL_ADDRESS,
    bk.CITY,
    bk.STATE,
    bk.ORIGINAL_PHONE,
    COUNT(*) OVER (PARTITION BY MIN(GROUP_ID)) AS GROUP_SIZE,
    CURRENT_TIMESTAMP() AS GROUPED_AT
FROM group_propagation gp
JOIN CURATED_DEV.MDM_MATCHING.CUSTOMER_BLOCKING_KEYS bk 
    ON gp.SOURCE_SYSTEM = bk.SOURCE_SYSTEM AND gp.SOURCE_ID = bk.SOURCE_ID
GROUP BY gp.SOURCE_SYSTEM, gp.SOURCE_ID, gp.GROUP_ID, 
         bk.ORIGINAL_NAME, bk.ORIGINAL_ADDRESS, bk.CITY, bk.STATE, bk.ORIGINAL_PHONE;

-- Apply tags
ALTER TABLE CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_GROUPS
    SET TAG GOVERNANCE.TAGS.RECORD_TYPE = 'CANDIDATE',
            GOVERNANCE.TAGS.MATCH_STATUS = 'MATCHED';

-- ═══════════════════════════════════════════════════════════════════════════
-- PART 8: PRODUCT MATCHING (Simpler - Based on MFG Part Number and UPC)
-- ═══════════════════════════════════════════════════════════════════════════

-- Product blocking keys
CREATE OR REPLACE TABLE CURATED_DEV.MDM_MATCHING.PRODUCT_BLOCKING_KEYS AS
SELECT
    SUPPLIER_NAME AS SOURCE_SYSTEM,
    PRODUCT_ID AS SOURCE_ID,
    SUPPLIER_SKU,
    MFG_PART_NUMBER,
    UPPER(REGEXP_REPLACE(MFG_PART_NUMBER, '[^A-Z0-9]', '')) AS NORMALIZED_MFG_PART,
    MANUFACTURER_NAME,
    UPC_CODE,
    PRODUCT_NAME,
    UPPER(REGEXP_REPLACE(PRODUCT_NAME, '[^A-Z0-9 ]', '')) AS NORMALIZED_PRODUCT_NAME,
    CATEGORY_L1,
    CATEGORY_L2,
    CATEGORY_L3,
    LIST_PRICE,
    _IS_CURRENT
FROM RAW_DEV.RAW_SUPPLIER.PRODUCT_RAW
WHERE _IS_CURRENT = TRUE;

-- Product match scores (simpler matching for products)
CREATE OR REPLACE TABLE CURATED_DEV.MDM_MATCHING.PRODUCT_MATCH_SCORES AS
SELECT
    a.SOURCE_SYSTEM AS SOURCE_A,
    a.SOURCE_ID AS ID_A,
    a.PRODUCT_NAME AS NAME_A,
    a.MFG_PART_NUMBER AS MFG_PART_A,
    a.UPC_CODE AS UPC_A,
    a.LIST_PRICE AS PRICE_A,
    
    b.SOURCE_SYSTEM AS SOURCE_B,
    b.SOURCE_ID AS ID_B,
    b.PRODUCT_NAME AS NAME_B,
    b.MFG_PART_NUMBER AS MFG_PART_B,
    b.UPC_CODE AS UPC_B,
    b.LIST_PRICE AS PRICE_B,
    
    -- Exact matches on key identifiers
    CASE WHEN a.NORMALIZED_MFG_PART = b.NORMALIZED_MFG_PART AND a.NORMALIZED_MFG_PART IS NOT NULL THEN 1.0 ELSE 0.0 END AS MFG_PART_SCORE,
    CASE WHEN a.UPC_CODE = b.UPC_CODE AND a.UPC_CODE IS NOT NULL THEN 1.0 ELSE 0.0 END AS UPC_SCORE,
    JARO_WINKLER_SIMILARITY(a.NORMALIZED_PRODUCT_NAME, b.NORMALIZED_PRODUCT_NAME) AS NAME_SCORE,
    CASE WHEN a.MANUFACTURER_NAME = b.MANUFACTURER_NAME THEN 1.0 ELSE 0.5 END AS MANUFACTURER_SCORE,
    
    -- Composite score for products
    (
        0.30 * CASE WHEN a.NORMALIZED_MFG_PART = b.NORMALIZED_MFG_PART AND a.NORMALIZED_MFG_PART IS NOT NULL THEN 1.0 ELSE 0.0 END +
        0.25 * CASE WHEN a.UPC_CODE = b.UPC_CODE AND a.UPC_CODE IS NOT NULL THEN 1.0 ELSE 0.0 END +
        0.25 * JARO_WINKLER_SIMILARITY(a.NORMALIZED_PRODUCT_NAME, b.NORMALIZED_PRODUCT_NAME) +
        0.15 * CASE WHEN a.MANUFACTURER_NAME = b.MANUFACTURER_NAME THEN 1.0 ELSE 0.5 END +
        0.05 * CASE WHEN a.CATEGORY_L1 = b.CATEGORY_L1 THEN 1.0 ELSE 0.0 END
    ) AS COMPOSITE_SCORE,
    
    CURRENT_TIMESTAMP() AS SCORED_AT

FROM CURATED_DEV.MDM_MATCHING.PRODUCT_BLOCKING_KEYS a
JOIN CURATED_DEV.MDM_MATCHING.PRODUCT_BLOCKING_KEYS b
    ON (
        -- Block on MFG part number or manufacturer
        a.NORMALIZED_MFG_PART = b.NORMALIZED_MFG_PART
        OR a.UPC_CODE = b.UPC_CODE
        OR (a.MANUFACTURER_NAME = b.MANUFACTURER_NAME AND SUBSTR(a.NORMALIZED_PRODUCT_NAME, 1, 10) = SUBSTR(b.NORMALIZED_PRODUCT_NAME, 1, 10))
    )
WHERE a.SOURCE_SYSTEM < b.SOURCE_SYSTEM  -- Cross-supplier matches only
  AND (
      -- At least one strong identifier match
      a.NORMALIZED_MFG_PART = b.NORMALIZED_MFG_PART
      OR a.UPC_CODE = b.UPC_CODE
      OR JARO_WINKLER_SIMILARITY(a.NORMALIZED_PRODUCT_NAME, b.NORMALIZED_PRODUCT_NAME) > 0.85
  );

-- Product match groups
CREATE OR REPLACE TABLE CURATED_DEV.MDM_MATCHING.PRODUCT_MATCH_GROUPS AS
SELECT
    'P' || LPAD(DENSE_RANK() OVER (ORDER BY LEAST(ID_A, ID_B))::VARCHAR, 10, '0') AS MATCH_GROUP_ID,
    SOURCE_A AS SOURCE_SYSTEM,
    ID_A AS SOURCE_ID,
    NAME_A AS PRODUCT_NAME,
    MFG_PART_A AS MFG_PART_NUMBER,
    COMPOSITE_SCORE AS MATCH_CONFIDENCE,
    CURRENT_TIMESTAMP() AS GROUPED_AT
FROM CURATED_DEV.MDM_MATCHING.PRODUCT_MATCH_SCORES
WHERE COMPOSITE_SCORE >= 0.80

UNION ALL

SELECT
    'P' || LPAD(DENSE_RANK() OVER (ORDER BY LEAST(ID_A, ID_B))::VARCHAR, 10, '0') AS MATCH_GROUP_ID,
    SOURCE_B AS SOURCE_SYSTEM,
    ID_B AS SOURCE_ID,
    NAME_B AS PRODUCT_NAME,
    MFG_PART_B AS MFG_PART_NUMBER,
    COMPOSITE_SCORE AS MATCH_CONFIDENCE,
    CURRENT_TIMESTAMP() AS GROUPED_AT
FROM CURATED_DEV.MDM_MATCHING.PRODUCT_MATCH_SCORES
WHERE COMPOSITE_SCORE >= 0.80;

-- ═══════════════════════════════════════════════════════════════════════════
-- VERIFICATION
-- ═══════════════════════════════════════════════════════════════════════════

SELECT 'MDM Matching Pipeline Complete' AS STATUS;

-- Match statistics
SELECT 'Customer Candidate Pairs' AS METRIC, COUNT(*) AS COUNT 
FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_CANDIDATE_PAIRS
UNION ALL
SELECT 'Customer Match Scores' AS METRIC, COUNT(*) AS COUNT 
FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_SCORES
UNION ALL
SELECT 'Customer Match Decisions' AS METRIC, COUNT(*) AS COUNT 
FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
UNION ALL
SELECT 'Customer Match Groups' AS METRIC, COUNT(DISTINCT MATCH_GROUP_ID) AS COUNT 
FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_GROUPS
UNION ALL
SELECT 'Product Match Groups' AS METRIC, COUNT(DISTINCT MATCH_GROUP_ID) AS COUNT 
FROM CURATED_DEV.MDM_MATCHING.PRODUCT_MATCH_GROUPS;

-- Match decision breakdown
SELECT MATCH_DECISION, COUNT(*) AS COUNT
FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
GROUP BY MATCH_DECISION
ORDER BY COUNT DESC;

-- Sample high-confidence matches
SELECT * FROM CURATED_DEV.MDM_MATCHING.CUSTOMER_MATCH_DECISIONS
WHERE MATCH_DECISION = 'AUTO_MERGE'
ORDER BY COMPOSITE_SCORE DESC
LIMIT 10;
