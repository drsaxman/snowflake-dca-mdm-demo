-- ============================================================================
-- SYNTHETIC DATA GENERATION - 12K Customers, 100K Products
-- ============================================================================
-- This script generates realistic synthetic data with:
--   1. 12,000 customer records across Salesforce and Oracle
--   2. 100,000 product records across Ferguson, HD Supply, Grainger, MSC
--   3. Intentional duplicates with various matching patterns
--   4. Realistic data variations for MDM matching scenarios
--
-- Duplicate Patterns:
--   • Exact duplicates (5%)
--   • Typos/misspellings (15%)
--   • Abbreviation variations (20%)
--   • Address format differences (25%)
--   • Phone/email variations (20%)
--   • Business name changes (10%)
--   • Subsidiary/parent relationships (5%)
-- ============================================================================

USE ROLE DATA_ADMIN;
USE DATABASE RAW_DEV;
USE WAREHOUSE MDM_TRANSFORM_WH;

-- ═══════════════════════════════════════════════════════════════════════════
-- HELPER TABLES FOR DATA GENERATION
-- ═══════════════════════════════════════════════════════════════════════════

-- Create reference data for realistic generation
CREATE OR REPLACE TEMPORARY TABLE COMPANY_WORDS AS
SELECT COLUMN1 AS WORD FROM VALUES
('Acme'), ('Global'), ('National'), ('American'), ('United'), ('Premier'),
('Advanced'), ('First'), ('Elite'), ('Pacific'), ('Atlantic'), ('Central'),
('Northern'), ('Southern'), ('Eastern'), ('Western'), ('Metro'), ('Capital'),
('Precision'), ('Dynamic'), ('Innovative'), ('Strategic'), ('Integrated'),
('Professional'), ('Superior'), ('Quality'), ('Standard'), ('Custom'),
('Industrial'), ('Commercial'), ('Residential'), ('Municipal'), ('Federal'),
('Construction'), ('Building'), ('Development'), ('Properties'), ('Holdings'),
('Supply'), ('Materials'), ('Products'), ('Solutions'), ('Services'),
('Systems'), ('Technologies'), ('Engineering'), ('Manufacturing'), ('Fabrication'),
('Plumbing'), ('HVAC'), ('Electrical'), ('Mechanical'), ('Structural');

CREATE OR REPLACE TEMPORARY TABLE COMPANY_SUFFIXES AS
SELECT COLUMN1 AS SUFFIX FROM VALUES
('Inc'), ('LLC'), ('Corp'), ('Co'), ('Company'), ('Ltd'), ('Group'),
('Industries'), ('Enterprises'), ('Associates'), ('Partners'), ('Holdings'),
('International'), ('Worldwide'), ('America'), ('USA'), ('North America');

CREATE OR REPLACE TEMPORARY TABLE STREET_NAMES AS
SELECT COLUMN1 AS STREET FROM VALUES
('Main'), ('Oak'), ('Maple'), ('Cedar'), ('Pine'), ('Elm'), ('Washington'),
('Lincoln'), ('Jefferson'), ('Madison'), ('Jackson'), ('Adams'), ('Monroe'),
('Industrial'), ('Commerce'), ('Business'), ('Corporate'), ('Technology'),
('Innovation'), ('Enterprise'), ('Market'), ('Trade'), ('Exchange'),
('Harbor'), ('River'), ('Lake'), ('Mountain'), ('Valley'), ('Hill'), ('Park'),
('First'), ('Second'), ('Third'), ('Fourth'), ('Fifth'), ('Sixth'),
('Center'), ('Central'), ('North'), ('South'), ('East'), ('West');

CREATE OR REPLACE TEMPORARY TABLE CITIES_STATES AS
SELECT * FROM VALUES
('New York', 'NY', '10001'), ('Los Angeles', 'CA', '90001'), ('Chicago', 'IL', '60601'),
('Houston', 'TX', '77001'), ('Phoenix', 'AZ', '85001'), ('Philadelphia', 'PA', '19101'),
('San Antonio', 'TX', '78201'), ('San Diego', 'CA', '92101'), ('Dallas', 'TX', '75201'),
('San Jose', 'CA', '95101'), ('Austin', 'TX', '78701'), ('Jacksonville', 'FL', '32099'),
('Fort Worth', 'TX', '76101'), ('Columbus', 'OH', '43201'), ('Charlotte', 'NC', '28201'),
('San Francisco', 'CA', '94101'), ('Indianapolis', 'IN', '46201'), ('Seattle', 'WA', '98101'),
('Denver', 'CO', '80201'), ('Boston', 'MA', '02101'), ('Nashville', 'TN', '37201'),
('Baltimore', 'MD', '21201'), ('Oklahoma City', 'OK', '73101'), ('Louisville', 'KY', '40201'),
('Portland', 'OR', '97201'), ('Las Vegas', 'NV', '89101'), ('Milwaukee', 'WI', '53201'),
('Albuquerque', 'NM', '87101'), ('Tucson', 'AZ', '85701'), ('Fresno', 'CA', '93701'),
('Sacramento', 'CA', '95801'), ('Atlanta', 'GA', '30301'), ('Miami', 'FL', '33101'),
('Cleveland', 'OH', '44101'), ('Pittsburgh', 'PA', '15201'), ('Minneapolis', 'MN', '55401')
AS t(CITY, STATE, ZIP_PREFIX);

CREATE OR REPLACE TEMPORARY TABLE INDUSTRIES AS
SELECT COLUMN1 AS INDUSTRY FROM VALUES
('Construction'), ('Manufacturing'), ('Real Estate'), ('Healthcare'),
('Education'), ('Retail'), ('Hospitality'), ('Transportation'),
('Energy'), ('Utilities'), ('Government'), ('Technology'),
('Professional Services'), ('Financial Services'), ('Agriculture');

CREATE OR REPLACE TEMPORARY TABLE PRODUCT_CATEGORIES AS
SELECT * FROM VALUES
('Plumbing', 'Fixtures', 'Faucets'),
('Plumbing', 'Fixtures', 'Sinks'),
('Plumbing', 'Fixtures', 'Toilets'),
('Plumbing', 'Pipes', 'Copper'),
('Plumbing', 'Pipes', 'PVC'),
('Plumbing', 'Valves', 'Ball Valves'),
('Plumbing', 'Valves', 'Gate Valves'),
('HVAC', 'Equipment', 'Air Handlers'),
('HVAC', 'Equipment', 'Condensers'),
('HVAC', 'Equipment', 'Furnaces'),
('HVAC', 'Ductwork', 'Flex Duct'),
('HVAC', 'Ductwork', 'Sheet Metal'),
('HVAC', 'Controls', 'Thermostats'),
('Waterworks', 'Hydrants', 'Fire Hydrants'),
('Waterworks', 'Meters', 'Water Meters'),
('Waterworks', 'Valves', 'Butterfly Valves'),
('Electrical', 'Wiring', 'Romex'),
('Electrical', 'Panels', 'Load Centers'),
('Electrical', 'Lighting', 'LED Fixtures'),
('Industrial', 'Safety', 'Hard Hats'),
('Industrial', 'Tools', 'Power Tools'),
('Industrial', 'Fasteners', 'Bolts'),
('Industrial', 'Fasteners', 'Screws'),
('Building', 'Lumber', 'Dimensional'),
('Building', 'Drywall', 'Gypsum Board'),
('Building', 'Insulation', 'Fiberglass'),
('Building', 'Roofing', 'Shingles'),
('Building', 'Flooring', 'Tile'),
('Building', 'Flooring', 'Hardwood'),
('MRO', 'Cleaning', 'Chemicals'),
('MRO', 'Janitorial', 'Equipment'),
('MRO', 'Safety', 'PPE')
AS t(CAT_L1, CAT_L2, CAT_L3);

CREATE OR REPLACE TEMPORARY TABLE MANUFACTURERS AS
SELECT COLUMN1 AS MFG FROM VALUES
('Kohler'), ('Moen'), ('Delta'), ('American Standard'), ('TOTO'),
('Carrier'), ('Trane'), ('Lennox'), ('Rheem'), ('Goodman'),
('Milwaukee Tool'), ('DeWalt'), ('Makita'), ('Bosch'), ('Stanley'),
('Mueller'), ('Victaulic'), ('Nibco'), ('Watts'), ('Zurn'),
('Siemens'), ('Honeywell'), ('Johnson Controls'), ('Emerson'), ('Schneider'),
('3M'), ('Grainger'), ('Fastenal'), ('Uline'), ('MSC Industrial'),
('GAF'), ('Owens Corning'), ('CertainTeed'), ('Johns Manville'), ('Knauf');

-- ═══════════════════════════════════════════════════════════════════════════
-- STORED PROCEDURES FOR DATA GENERATION
-- ═══════════════════════════════════════════════════════════════════════════

-- Function to introduce typos
CREATE OR REPLACE FUNCTION INTRODUCE_TYPO(INPUT_STRING VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    CASE 
        WHEN RANDOM() < 0.3 THEN 
            -- Swap two adjacent characters
            CASE WHEN LENGTH(INPUT_STRING) >= 2 THEN
                CONCAT(
                    SUBSTR(INPUT_STRING, 1, FLOOR(RANDOM() * (LENGTH(INPUT_STRING) - 1))::INT),
                    SUBSTR(INPUT_STRING, FLOOR(RANDOM() * (LENGTH(INPUT_STRING) - 1))::INT + 2, 1),
                    SUBSTR(INPUT_STRING, FLOOR(RANDOM() * (LENGTH(INPUT_STRING) - 1))::INT + 1, 1),
                    SUBSTR(INPUT_STRING, FLOOR(RANDOM() * (LENGTH(INPUT_STRING) - 1))::INT + 3)
                )
            ELSE INPUT_STRING END
        WHEN RANDOM() < 0.6 THEN
            -- Double a letter
            REPLACE(INPUT_STRING, 'e', 'ee')
        ELSE
            -- Remove a letter
            CASE WHEN LENGTH(INPUT_STRING) >= 3 THEN
                CONCAT(
                    SUBSTR(INPUT_STRING, 1, FLOOR(RANDOM() * LENGTH(INPUT_STRING))::INT),
                    SUBSTR(INPUT_STRING, FLOOR(RANDOM() * LENGTH(INPUT_STRING))::INT + 2)
                )
            ELSE INPUT_STRING END
    END
$$;

-- Function to create abbreviation variations
CREATE OR REPLACE FUNCTION ABBREVIATE_COMPANY(INPUT_STRING VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    CASE 
        WHEN RANDOM() < 0.25 THEN REPLACE(INPUT_STRING, 'Incorporated', 'Inc')
        WHEN RANDOM() < 0.50 THEN REPLACE(REPLACE(INPUT_STRING, 'Corporation', 'Corp'), 'Company', 'Co')
        WHEN RANDOM() < 0.75 THEN REPLACE(INPUT_STRING, 'Limited', 'Ltd')
        ELSE REPLACE(REPLACE(REPLACE(INPUT_STRING, ' Inc', ''), ' LLC', ''), ' Corp', '')
    END
$$;

-- Function to format phone numbers differently
CREATE OR REPLACE FUNCTION FORMAT_PHONE_VARIATION(AREA_CODE VARCHAR, EXCHANGE VARCHAR, SUBSCRIBER VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    CASE FLOOR(RANDOM() * 5)::INT
        WHEN 0 THEN CONCAT('(', AREA_CODE, ') ', EXCHANGE, '-', SUBSCRIBER)
        WHEN 1 THEN CONCAT(AREA_CODE, '-', EXCHANGE, '-', SUBSCRIBER)
        WHEN 2 THEN CONCAT(AREA_CODE, '.', EXCHANGE, '.', SUBSCRIBER)
        WHEN 3 THEN CONCAT('1-', AREA_CODE, '-', EXCHANGE, '-', SUBSCRIBER)
        ELSE CONCAT(AREA_CODE, EXCHANGE, SUBSCRIBER)
    END
$$;

-- ═══════════════════════════════════════════════════════════════════════════
-- GENERATE SALESFORCE ACCOUNTS (8,000 records)
-- ═══════════════════════════════════════════════════════════════════════════

-- Generate base customer data
CREATE OR REPLACE TEMPORARY TABLE BASE_CUSTOMERS AS
WITH numbered AS (
    SELECT 
        SEQ4() AS ROW_NUM,
        UUID_STRING() AS BASE_ID
    FROM TABLE(GENERATOR(ROWCOUNT => 6000))
)
SELECT
    n.ROW_NUM,
    n.BASE_ID,
    -- Generate company name from words
    CONCAT(
        w1.WORD, ' ', 
        CASE WHEN RANDOM() > 0.5 THEN CONCAT(w2.WORD, ' ') ELSE '' END,
        s.SUFFIX
    ) AS COMPANY_NAME,
    -- Select city/state/zip
    cs.CITY,
    cs.STATE,
    CONCAT(cs.ZIP_PREFIX, LPAD(FLOOR(RANDOM() * 100)::VARCHAR, 2, '0')) AS ZIP,
    -- Generate address
    CONCAT(
        FLOOR(RANDOM() * 9999 + 1)::VARCHAR, ' ',
        st.STREET, ' ',
        CASE FLOOR(RANDOM() * 4)::INT
            WHEN 0 THEN 'Street'
            WHEN 1 THEN 'Avenue'
            WHEN 2 THEN 'Boulevard'
            ELSE 'Drive'
        END
    ) AS STREET_ADDRESS,
    -- Industry
    ind.INDUSTRY,
    -- Phone components
    LPAD(FLOOR(RANDOM() * 900 + 100)::VARCHAR, 3, '0') AS AREA_CODE,
    LPAD(FLOOR(RANDOM() * 900 + 100)::VARCHAR, 3, '0') AS EXCHANGE,
    LPAD(FLOOR(RANDOM() * 9000 + 1000)::VARCHAR, 4, '0') AS SUBSCRIBER,
    -- Revenue
    FLOOR(RANDOM() * 100000000 + 100000)::NUMBER(18,2) AS REVENUE,
    -- Employees
    FLOOR(RANDOM() * 10000 + 10)::INT AS EMPLOYEES,
    -- Is duplicate flag (for tracking)
    CASE WHEN RANDOM() < 0.25 THEN TRUE ELSE FALSE END AS CREATE_DUPLICATE
FROM numbered n
CROSS JOIN LATERAL (SELECT WORD FROM COMPANY_WORDS SAMPLE (1 ROWS)) w1
CROSS JOIN LATERAL (SELECT WORD FROM COMPANY_WORDS SAMPLE (1 ROWS)) w2
CROSS JOIN LATERAL (SELECT SUFFIX FROM COMPANY_SUFFIXES SAMPLE (1 ROWS)) s
CROSS JOIN LATERAL (SELECT * FROM CITIES_STATES SAMPLE (1 ROWS)) cs
CROSS JOIN LATERAL (SELECT STREET FROM STREET_NAMES SAMPLE (1 ROWS)) st
CROSS JOIN LATERAL (SELECT INDUSTRY FROM INDUSTRIES SAMPLE (1 ROWS)) ind;

-- Insert Salesforce Accounts
INSERT INTO RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW (
    SF_ACCOUNT_ID,
    ACCOUNT_NAME,
    ACCOUNT_TYPE,
    INDUSTRY,
    ANNUAL_REVENUE,
    NUMBER_OF_EMPLOYEES,
    WEBSITE,
    PHONE,
    BILLING_STREET,
    BILLING_CITY,
    BILLING_STATE,
    BILLING_POSTAL_CODE,
    BILLING_COUNTRY,
    SHIPPING_STREET,
    SHIPPING_CITY,
    SHIPPING_STATE,
    SHIPPING_POSTAL_CODE,
    SHIPPING_COUNTRY,
    SF_CREATED_DATE,
    SF_LAST_MODIFIED_DATE,
    _LOADED_AT,
    _ROW_HASH,
    _VALID_FROM,
    _IS_CURRENT
)
SELECT
    -- Generate Salesforce-style ID
    CONCAT('001', SUBSTR(MD5(BASE_ID), 1, 15)) AS SF_ACCOUNT_ID,
    COMPANY_NAME,
    CASE WHEN RANDOM() > 0.3 THEN 'Customer' ELSE 'Prospect' END AS ACCOUNT_TYPE,
    INDUSTRY,
    REVENUE,
    EMPLOYEES,
    LOWER(CONCAT('www.', REPLACE(REPLACE(REPLACE(COMPANY_NAME, ' ', ''), ',', ''), '.', ''), '.com')) AS WEBSITE,
    FORMAT_PHONE_VARIATION(AREA_CODE, EXCHANGE, SUBSCRIBER) AS PHONE,
    STREET_ADDRESS AS BILLING_STREET,
    CITY AS BILLING_CITY,
    STATE AS BILLING_STATE,
    ZIP AS BILLING_POSTAL_CODE,
    'USA' AS BILLING_COUNTRY,
    STREET_ADDRESS AS SHIPPING_STREET,
    CITY AS SHIPPING_CITY,
    STATE AS SHIPPING_STATE,
    ZIP AS SHIPPING_POSTAL_CODE,
    'USA' AS SHIPPING_COUNTRY,
    DATEADD('day', -FLOOR(RANDOM() * 1095), CURRENT_DATE()) AS SF_CREATED_DATE,
    DATEADD('day', -FLOOR(RANDOM() * 30), CURRENT_DATE()) AS SF_LAST_MODIFIED_DATE,
    CURRENT_TIMESTAMP() AS _LOADED_AT,
    MD5(CONCAT(COMPANY_NAME, STREET_ADDRESS, PHONE)) AS _ROW_HASH,
    CURRENT_TIMESTAMP() AS _VALID_FROM,
    TRUE AS _IS_CURRENT
FROM BASE_CUSTOMERS;

-- Insert duplicate records with variations (2,000 more = 8,000 total)
INSERT INTO RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW (
    SF_ACCOUNT_ID,
    ACCOUNT_NAME,
    ACCOUNT_TYPE,
    INDUSTRY,
    ANNUAL_REVENUE,
    NUMBER_OF_EMPLOYEES,
    WEBSITE,
    PHONE,
    BILLING_STREET,
    BILLING_CITY,
    BILLING_STATE,
    BILLING_POSTAL_CODE,
    BILLING_COUNTRY,
    SF_CREATED_DATE,
    SF_LAST_MODIFIED_DATE,
    _LOADED_AT,
    _ROW_HASH,
    _VALID_FROM,
    _IS_CURRENT
)
SELECT
    CONCAT('001', SUBSTR(MD5(CONCAT(BASE_ID, 'DUP')), 1, 15)) AS SF_ACCOUNT_ID,
    -- Apply various duplicate patterns
    CASE FLOOR(RANDOM() * 6)::INT
        WHEN 0 THEN COMPANY_NAME  -- Exact duplicate
        WHEN 1 THEN INTRODUCE_TYPO(COMPANY_NAME)  -- Typo
        WHEN 2 THEN ABBREVIATE_COMPANY(COMPANY_NAME)  -- Abbreviation
        WHEN 3 THEN UPPER(COMPANY_NAME)  -- Case variation
        WHEN 4 THEN CONCAT(COMPANY_NAME, ' - ', CITY)  -- With location
        ELSE REPLACE(COMPANY_NAME, ' ', '')  -- No spaces
    END AS ACCOUNT_NAME,
    ACCOUNT_TYPE,
    INDUSTRY,
    REVENUE * (1 + (RANDOM() - 0.5) * 0.1),  -- Slight revenue variation
    EMPLOYEES,
    WEBSITE,
    FORMAT_PHONE_VARIATION(AREA_CODE, EXCHANGE, SUBSCRIBER) AS PHONE,  -- Different format
    -- Address variations
    CASE FLOOR(RANDOM() * 3)::INT
        WHEN 0 THEN STREET_ADDRESS
        WHEN 1 THEN UPPER(STREET_ADDRESS)
        ELSE REPLACE(STREET_ADDRESS, 'Street', 'St')
    END AS BILLING_STREET,
    CITY,
    STATE,
    ZIP,
    'United States' AS BILLING_COUNTRY,  -- Different country format
    DATEADD('day', FLOOR(RANDOM() * 30), SF_CREATED_DATE) AS SF_CREATED_DATE,
    CURRENT_TIMESTAMP() AS SF_LAST_MODIFIED_DATE,
    CURRENT_TIMESTAMP() AS _LOADED_AT,
    MD5(CONCAT(COMPANY_NAME, 'DUP', STREET_ADDRESS)) AS _ROW_HASH,
    CURRENT_TIMESTAMP() AS _VALID_FROM,
    TRUE AS _IS_CURRENT
FROM (
    SELECT *, 
           DATEADD('day', -FLOOR(RANDOM() * 1095), CURRENT_DATE()) AS SF_CREATED_DATE,
           'Customer' AS ACCOUNT_TYPE
    FROM BASE_CUSTOMERS 
    WHERE CREATE_DUPLICATE = TRUE
    LIMIT 2000
);

-- ═══════════════════════════════════════════════════════════════════════════
-- GENERATE ORACLE CUSTOMERS (6,000 records with cross-system overlap)
-- ═══════════════════════════════════════════════════════════════════════════

INSERT INTO RAW_DEV.RAW_ORACLE.CUSTOMER_RAW (
    ORA_CUSTOMER_ID,
    CUSTOMER_NAME,
    CUSTOMER_NUMBER,
    CUSTOMER_TYPE,
    CUSTOMER_CLASS,
    CREDIT_RATING,
    CREDIT_LIMIT,
    PAYMENT_TERMS,
    ADDRESS_LINE_1,
    ADDRESS_LINE_2,
    CITY,
    STATE,
    POSTAL_CODE,
    COUNTRY,
    PHONE_NUMBER,
    EMAIL_ADDRESS,
    ORA_CREATION_DATE,
    ORA_LAST_UPDATE_DATE,
    ORA_STATUS,
    _LOADED_AT,
    _ROW_HASH,
    _VALID_FROM,
    _IS_CURRENT
)
-- First batch: 3,000 records that overlap with Salesforce (different variations)
SELECT
    ROW_NUMBER() OVER (ORDER BY SF_ACCOUNT_ID) + 10000 AS ORA_CUSTOMER_ID,
    -- Create variations of the Salesforce name
    CASE FLOOR(RANDOM() * 5)::INT
        WHEN 0 THEN ACCOUNT_NAME
        WHEN 1 THEN ABBREVIATE_COMPANY(ACCOUNT_NAME)
        WHEN 2 THEN CONCAT('The ', ACCOUNT_NAME)
        WHEN 3 THEN REPLACE(ACCOUNT_NAME, 'Inc', 'Incorporated')
        ELSE UPPER(ACCOUNT_NAME)
    END AS CUSTOMER_NAME,
    CONCAT('C', LPAD(ROW_NUMBER() OVER (ORDER BY SF_ACCOUNT_ID)::VARCHAR, 8, '0')) AS CUSTOMER_NUMBER,
    'External' AS CUSTOMER_TYPE,
    CASE FLOOR(RANDOM() * 3)::INT
        WHEN 0 THEN 'A - Premium'
        WHEN 1 THEN 'B - Standard'
        ELSE 'C - Basic'
    END AS CUSTOMER_CLASS,
    CASE FLOOR(RANDOM() * 4)::INT
        WHEN 0 THEN 'AAA'
        WHEN 1 THEN 'AA'
        WHEN 2 THEN 'A'
        ELSE 'BBB'
    END AS CREDIT_RATING,
    FLOOR(RANDOM() * 500000 + 10000)::NUMBER(18,2) AS CREDIT_LIMIT,
    CASE FLOOR(RANDOM() * 4)::INT
        WHEN 0 THEN 'Net 30'
        WHEN 1 THEN 'Net 60'
        WHEN 2 THEN 'Net 45'
        ELSE '2/10 Net 30'
    END AS PAYMENT_TERMS,
    -- Address with variations
    CASE FLOOR(RANDOM() * 3)::INT
        WHEN 0 THEN BILLING_STREET
        WHEN 1 THEN REPLACE(REPLACE(BILLING_STREET, 'Street', 'St.'), 'Avenue', 'Ave.')
        ELSE CONCAT(BILLING_STREET, ', Suite ', FLOOR(RANDOM() * 500)::VARCHAR)
    END AS ADDRESS_LINE_1,
    NULL AS ADDRESS_LINE_2,
    BILLING_CITY,
    BILLING_STATE,
    BILLING_POSTAL_CODE,
    'US' AS COUNTRY,  -- Different format than Salesforce
    -- Phone with different format
    CONCAT('+1 ', REPLACE(REPLACE(PHONE, '(', ''), ')', '')) AS PHONE_NUMBER,
    LOWER(CONCAT(
        REPLACE(SUBSTR(ACCOUNT_NAME, 1, 10), ' ', '.'),
        '@',
        REPLACE(REPLACE(ACCOUNT_NAME, ' ', ''), ',', ''),
        '.com'
    )) AS EMAIL_ADDRESS,
    DATEADD('day', -FLOOR(RANDOM() * 1825), CURRENT_DATE()) AS ORA_CREATION_DATE,
    DATEADD('day', -FLOOR(RANDOM() * 30), CURRENT_DATE()) AS ORA_LAST_UPDATE_DATE,
    'A' AS ORA_STATUS,
    CURRENT_TIMESTAMP() AS _LOADED_AT,
    MD5(CONCAT(ACCOUNT_NAME, BILLING_STREET, PHONE)) AS _ROW_HASH,
    CURRENT_TIMESTAMP() AS _VALID_FROM,
    TRUE AS _IS_CURRENT
FROM RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW
WHERE _IS_CURRENT = TRUE
SAMPLE (3000 ROWS)

UNION ALL

-- Second batch: 3,000 unique Oracle customers
SELECT
    ROW_NUMBER() OVER (ORDER BY BASE_ID) + 20000 AS ORA_CUSTOMER_ID,
    COMPANY_NAME AS CUSTOMER_NAME,
    CONCAT('C', LPAD((ROW_NUMBER() OVER (ORDER BY BASE_ID) + 10000)::VARCHAR, 8, '0')) AS CUSTOMER_NUMBER,
    'External' AS CUSTOMER_TYPE,
    CASE FLOOR(RANDOM() * 3)::INT
        WHEN 0 THEN 'A - Premium'
        WHEN 1 THEN 'B - Standard'
        ELSE 'C - Basic'
    END AS CUSTOMER_CLASS,
    CASE FLOOR(RANDOM() * 4)::INT
        WHEN 0 THEN 'AAA'
        WHEN 1 THEN 'AA'
        WHEN 2 THEN 'A'
        ELSE 'BBB'
    END AS CREDIT_RATING,
    FLOOR(RANDOM() * 500000 + 10000)::NUMBER(18,2) AS CREDIT_LIMIT,
    'Net 30' AS PAYMENT_TERMS,
    STREET_ADDRESS AS ADDRESS_LINE_1,
    NULL AS ADDRESS_LINE_2,
    CITY,
    STATE,
    ZIP AS POSTAL_CODE,
    'US' AS COUNTRY,
    FORMAT_PHONE_VARIATION(AREA_CODE, EXCHANGE, SUBSCRIBER) AS PHONE_NUMBER,
    LOWER(CONCAT(
        REPLACE(SUBSTR(COMPANY_NAME, 1, 10), ' ', '.'),
        '@',
        REPLACE(REPLACE(COMPANY_NAME, ' ', ''), ',', ''),
        '.com'
    )) AS EMAIL_ADDRESS,
    DATEADD('day', -FLOOR(RANDOM() * 1825), CURRENT_DATE()) AS ORA_CREATION_DATE,
    DATEADD('day', -FLOOR(RANDOM() * 30), CURRENT_DATE()) AS ORA_LAST_UPDATE_DATE,
    'A' AS ORA_STATUS,
    CURRENT_TIMESTAMP() AS _LOADED_AT,
    MD5(CONCAT(COMPANY_NAME, STREET_ADDRESS, AREA_CODE)) AS _ROW_HASH,
    CURRENT_TIMESTAMP() AS _VALID_FROM,
    TRUE AS _IS_CURRENT
FROM BASE_CUSTOMERS
WHERE ROW_NUM > 3000
LIMIT 3000;

-- ═══════════════════════════════════════════════════════════════════════════
-- GENERATE PRODUCTS (100,000 records across 4 suppliers)
-- ═══════════════════════════════════════════════════════════════════════════

-- Generate products for each supplier with realistic building materials data
INSERT INTO RAW_DEV.RAW_SUPPLIER.PRODUCT_RAW (
    PRODUCT_ID,
    SUPPLIER_NAME,
    SUPPLIER_SKU,
    MFG_PART_NUMBER,
    MANUFACTURER_NAME,
    UPC_CODE,
    PRODUCT_NAME,
    PRODUCT_DESCRIPTION,
    CATEGORY_L1,
    CATEGORY_L2,
    CATEGORY_L3,
    BRAND,
    SIZE_VALUE,
    SIZE_UNIT,
    LIST_PRICE,
    CURRENCY_CODE,
    UNIT_OF_MEASURE,
    MIN_ORDER_QUANTITY,
    LEAD_TIME_DAYS,
    IS_AVAILABLE,
    SUPPLIER_CREATED_DATE,
    SUPPLIER_MODIFIED_DATE,
    _LOADED_AT,
    _ROW_HASH,
    _VALID_FROM,
    _IS_CURRENT
)
WITH product_base AS (
    SELECT 
        SEQ4() AS ROW_NUM,
        UUID_STRING() AS BASE_PROD_ID,
        CASE (SEQ4() % 4)
            WHEN 0 THEN 'FERGUSON'
            WHEN 1 THEN 'HD_SUPPLY'
            WHEN 2 THEN 'GRAINGER'
            ELSE 'MSC'
        END AS SUPPLIER,
        -- Determine if this will be a cross-supplier duplicate
        CASE WHEN RANDOM() < 0.15 THEN TRUE ELSE FALSE END AS IS_CROSS_SUPPLIER
    FROM TABLE(GENERATOR(ROWCOUNT => 75000))  -- 75K unique, plus duplicates
)
SELECT
    CONCAT(pb.SUPPLIER, '-', SUBSTR(MD5(pb.BASE_PROD_ID), 1, 12)) AS PRODUCT_ID,
    pb.SUPPLIER AS SUPPLIER_NAME,
    CONCAT(
        CASE pb.SUPPLIER
            WHEN 'FERGUSON' THEN 'FRG'
            WHEN 'HD_SUPPLY' THEN 'HDS'
            WHEN 'GRAINGER' THEN 'GRN'
            ELSE 'MSC'
        END,
        LPAD(pb.ROW_NUM::VARCHAR, 8, '0')
    ) AS SUPPLIER_SKU,
    CONCAT(mfg.MFG, '-', LPAD(FLOOR(RANDOM() * 999999)::VARCHAR, 6, '0')) AS MFG_PART_NUMBER,
    mfg.MFG AS MANUFACTURER_NAME,
    LPAD(FLOOR(RANDOM() * 999999999999)::VARCHAR, 12, '0') AS UPC_CODE,
    -- Generate product name
    CONCAT(
        mfg.MFG, ' ',
        pc.CAT_L3, ' ',
        CASE FLOOR(RANDOM() * 5)::INT
            WHEN 0 THEN 'Standard'
            WHEN 1 THEN 'Premium'
            WHEN 2 THEN 'Professional'
            WHEN 3 THEN 'Heavy Duty'
            ELSE 'Commercial'
        END, ' ',
        CASE FLOOR(RANDOM() * 4)::INT
            WHEN 0 THEN 'Model A'
            WHEN 1 THEN 'Series B'
            WHEN 2 THEN 'Type C'
            ELSE 'Grade D'
        END
    ) AS PRODUCT_NAME,
    CONCAT('High quality ', LOWER(pc.CAT_L3), ' from ', mfg.MFG, '. Suitable for ', 
           LOWER(pc.CAT_L1), ' applications.') AS PRODUCT_DESCRIPTION,
    pc.CAT_L1 AS CATEGORY_L1,
    pc.CAT_L2 AS CATEGORY_L2,
    pc.CAT_L3 AS CATEGORY_L3,
    mfg.MFG AS BRAND,
    CASE FLOOR(RANDOM() * 10)::INT
        WHEN 0 THEN '1/2'
        WHEN 1 THEN '3/4'
        WHEN 2 THEN '1'
        WHEN 3 THEN '1.5'
        WHEN 4 THEN '2'
        WHEN 5 THEN '3'
        WHEN 6 THEN '4'
        WHEN 7 THEN '6'
        WHEN 8 THEN '8'
        ELSE '12'
    END AS SIZE_VALUE,
    CASE pc.CAT_L1
        WHEN 'Plumbing' THEN 'inch'
        WHEN 'HVAC' THEN 'ton'
        WHEN 'Electrical' THEN 'AWG'
        ELSE 'unit'
    END AS SIZE_UNIT,
    ROUND(RANDOM() * 500 + 10, 2)::NUMBER(12,4) AS LIST_PRICE,
    'USD' AS CURRENCY_CODE,
    CASE FLOOR(RANDOM() * 4)::INT
        WHEN 0 THEN 'EA'
        WHEN 1 THEN 'BX'
        WHEN 2 THEN 'CS'
        ELSE 'PK'
    END AS UNIT_OF_MEASURE,
    FLOOR(RANDOM() * 10 + 1)::INT AS MIN_ORDER_QUANTITY,
    FLOOR(RANDOM() * 14 + 1)::INT AS LEAD_TIME_DAYS,
    TRUE AS IS_AVAILABLE,
    DATEADD('day', -FLOOR(RANDOM() * 730), CURRENT_DATE()) AS SUPPLIER_CREATED_DATE,
    DATEADD('day', -FLOOR(RANDOM() * 30), CURRENT_DATE()) AS SUPPLIER_MODIFIED_DATE,
    CURRENT_TIMESTAMP() AS _LOADED_AT,
    MD5(CONCAT(pb.BASE_PROD_ID, mfg.MFG, pc.CAT_L1)) AS _ROW_HASH,
    CURRENT_TIMESTAMP() AS _VALID_FROM,
    TRUE AS _IS_CURRENT
FROM product_base pb
CROSS JOIN LATERAL (SELECT * FROM PRODUCT_CATEGORIES SAMPLE (1 ROWS)) pc
CROSS JOIN LATERAL (SELECT MFG FROM MANUFACTURERS SAMPLE (1 ROWS)) mfg;

-- Add cross-supplier product duplicates (same product, different supplier data)
-- This simulates the same manufacturer product being sold by multiple distributors
INSERT INTO RAW_DEV.RAW_SUPPLIER.PRODUCT_RAW (
    PRODUCT_ID,
    SUPPLIER_NAME,
    SUPPLIER_SKU,
    MFG_PART_NUMBER,
    MANUFACTURER_NAME,
    UPC_CODE,
    PRODUCT_NAME,
    PRODUCT_DESCRIPTION,
    CATEGORY_L1,
    CATEGORY_L2,
    CATEGORY_L3,
    BRAND,
    LIST_PRICE,
    UNIT_OF_MEASURE,
    LEAD_TIME_DAYS,
    IS_AVAILABLE,
    SUPPLIER_CREATED_DATE,
    _LOADED_AT,
    _ROW_HASH,
    _VALID_FROM,
    _IS_CURRENT
)
SELECT
    -- Different supplier, same base product
    CONCAT(
        CASE SUPPLIER_NAME
            WHEN 'FERGUSON' THEN 'HD_SUPPLY'
            WHEN 'HD_SUPPLY' THEN 'GRAINGER'
            WHEN 'GRAINGER' THEN 'MSC'
            ELSE 'FERGUSON'
        END,
        '-', SUBSTR(MD5(CONCAT(PRODUCT_ID, 'XSUP')), 1, 12)
    ) AS PRODUCT_ID,
    CASE SUPPLIER_NAME
        WHEN 'FERGUSON' THEN 'HD_SUPPLY'
        WHEN 'HD_SUPPLY' THEN 'GRAINGER'
        WHEN 'GRAINGER' THEN 'MSC'
        ELSE 'FERGUSON'
    END AS SUPPLIER_NAME,
    -- Different SKU
    CONCAT(
        CASE SUPPLIER_NAME
            WHEN 'FERGUSON' THEN 'HDS'
            WHEN 'HD_SUPPLY' THEN 'GRN'
            WHEN 'GRAINGER' THEN 'MSC'
            ELSE 'FRG'
        END,
        LPAD(FLOOR(RANDOM() * 99999999)::VARCHAR, 8, '0')
    ) AS SUPPLIER_SKU,
    -- Same MFG part number (key for matching)
    MFG_PART_NUMBER,
    MANUFACTURER_NAME,
    UPC_CODE,
    -- Slight product name variation
    CASE FLOOR(RANDOM() * 3)::INT
        WHEN 0 THEN PRODUCT_NAME
        WHEN 1 THEN UPPER(PRODUCT_NAME)
        ELSE REPLACE(PRODUCT_NAME, MANUFACTURER_NAME, CONCAT(MANUFACTURER_NAME, ' Brand'))
    END AS PRODUCT_NAME,
    PRODUCT_DESCRIPTION,
    CATEGORY_L1,
    CATEGORY_L2,
    CATEGORY_L3,
    BRAND,
    -- Slightly different pricing
    LIST_PRICE * (1 + (RANDOM() - 0.5) * 0.15) AS LIST_PRICE,
    UNIT_OF_MEASURE,
    LEAD_TIME_DAYS + FLOOR(RANDOM() * 5 - 2)::INT AS LEAD_TIME_DAYS,
    IS_AVAILABLE,
    SUPPLIER_CREATED_DATE,
    CURRENT_TIMESTAMP() AS _LOADED_AT,
    MD5(CONCAT(PRODUCT_ID, 'XSUP')) AS _ROW_HASH,
    CURRENT_TIMESTAMP() AS _VALID_FROM,
    TRUE AS _IS_CURRENT
FROM RAW_DEV.RAW_SUPPLIER.PRODUCT_RAW
WHERE _IS_CURRENT = TRUE
SAMPLE (25000 ROWS);  -- 25K cross-supplier duplicates = 100K total

-- ═══════════════════════════════════════════════════════════════════════════
-- VERIFICATION
-- ═══════════════════════════════════════════════════════════════════════════

SELECT 'Synthetic Data Generation Complete' AS STATUS;

-- Count records
SELECT 'Salesforce Accounts' AS SOURCE, COUNT(*) AS RECORD_COUNT 
FROM RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW WHERE _IS_CURRENT = TRUE
UNION ALL
SELECT 'Oracle Customers' AS SOURCE, COUNT(*) AS RECORD_COUNT 
FROM RAW_DEV.RAW_ORACLE.CUSTOMER_RAW WHERE _IS_CURRENT = TRUE
UNION ALL
SELECT 'Supplier Products' AS SOURCE, COUNT(*) AS RECORD_COUNT 
FROM RAW_DEV.RAW_SUPPLIER.PRODUCT_RAW WHERE _IS_CURRENT = TRUE;

-- Sample customer data
SELECT * FROM RAW_DEV.RAW_SALESFORCE.ACCOUNT_RAW WHERE _IS_CURRENT = TRUE LIMIT 10;
SELECT * FROM RAW_DEV.RAW_ORACLE.CUSTOMER_RAW WHERE _IS_CURRENT = TRUE LIMIT 10;
SELECT * FROM RAW_DEV.RAW_SUPPLIER.PRODUCT_RAW WHERE _IS_CURRENT = TRUE LIMIT 10;
