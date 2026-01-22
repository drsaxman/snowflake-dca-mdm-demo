# Snowflake MDM Demo - Project Description

## Overview

This project demonstrates a comprehensive **Master Data Management (MDM)** solution built on Snowflake's Data Cloud, showcasing how modern enterprises can solve the challenge of fragmented customer and product data across multiple source systems.

## The Business Problem

Organizations using multiple systems (CRM, ERP, Supplier Catalogs) face critical data challenges:

| Challenge | Business Impact |
|-----------|-----------------|
| **Duplicate Customer Records** | Inconsistent customer experience, inflated contact counts |
| **Conflicting Data** | Sales sees different customer data than Finance |
| **No Single Source of Truth** | Decision-making based on incomplete information |
| **Poor Data Quality** | Failed campaigns, incorrect invoices, compliance risks |
| **Cross-System Reconciliation** | Manual effort to match records across systems |

## The Solution

This MDM demo implements a **contract-first, AI-powered** approach to master data management:

### 1. Data Contracts
Every data source and golden record is governed by explicit contracts that define:
- Schema and column definitions
- Data quality rules and thresholds
- SLA requirements (freshness, completeness)
- Governance tags (PII, AI eligibility, classification)

### 2. ML-Powered Matching
Sophisticated algorithms identify duplicate records:
- **Fuzzy Matching**: Jaro-Winkler, Levenshtein, Soundex for name/address matching
- **Blocking Strategies**: Reduce comparison space from O(n²) to manageable pairs
- **Confidence Scoring**: Weighted combination of attribute similarities

### 3. AI Entity Resolution
For complex matching scenarios, Snowflake Cortex AI provides:
- Semantic understanding of business relationships
- Subsidiary/parent company identification
- Name change and M&A detection

### 4. Golden Records with SCD
Master records maintain full history using:
- **SCD Type 2**: Complete audit trail with validity timestamps
- **SCD Type 6**: Hybrid approach with current + previous values

### 5. Persona-Specific Semantic Views
Different business users see data relevant to their needs:
- **Sales Operations**: Customer 360, deduplication status
- **Finance**: Revenue reconciliation, credit management
- **Marketing**: Segments, campaign eligibility, consent

## Demonstration Scope

### Customer MDM (12,000 Records)
- **Sources**: Salesforce CRM, Oracle ERP
- **Challenges**: 
  - ~30% cross-system overlap
  - Typos, abbreviations, format variations
  - Different data in each system

### Product MDM (100,000 Records)
- **Sources**: Ferguson, HD Supply, Grainger, Fastenal, Applied
- **Challenges**:
  - Same products with different SKUs
  - Varying descriptions and categories
  - Price discrepancies

## Key Snowflake Capabilities Demonstrated

| Capability | Usage in Demo |
|------------|---------------|
| **Object Tagging** | PII classification, AI eligibility, MDM domain |
| **Tag-Based Masking** | Protect sensitive customer data |
| **Dynamic Tables** | Automated matching and golden record refresh |
| **Cortex LLM** | AI-assisted entity resolution |
| **Streamlit in Snowflake** | MDM Dashboard and match review UI |
| **Role-Based Access Control** | Persona-specific data access |
| **Semantic Views** | Natural language querying via Cortex Analyst |

## Architecture Principles

### 1. Contract-First Development
Data contracts are defined BEFORE data pipelines are built, ensuring:
- Clear expectations between producers and consumers
- Automated validation and enforcement
- Documented lineage and dependencies

### 2. Layered Data Architecture
```
RAW → MATCHING → CURATED (Golden) → SEMANTIC
```
Each layer has specific purposes and controls.

### 3. Separation of Concerns
- **Data Engineers**: Build and maintain pipelines
- **MDM Stewards**: Define matching rules, review candidates
- **Business Users**: Consume golden records via semantic views

### 4. Observability Built-In
Real-time monitoring of:
- Match rates and quality
- Golden record health
- Data quality scores
- SLA compliance

## Quick Start

See [README.md](README.md) for detailed installation instructions.

## Target Audience

This demo is designed for:
- **Data Leaders** evaluating MDM solutions
- **Solution Architects** designing data platforms
- **Data Engineers** implementing MDM pipelines
- **Business Stakeholders** understanding MDM value

## License

MIT License - See LICENSE file for details.
