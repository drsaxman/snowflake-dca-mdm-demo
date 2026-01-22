# MDM Sample Questions for Cortex Analyst

This document contains sample natural language questions that can be asked through Cortex Analyst or the MDM Dashboard.

## Sales Operations Questions

### Customer 360
- "Show me the Customer 360 for Acme Corporation"
- "Which customers have the highest annual revenue?"
- "List all customers in California with more than 100 employees"
- "Show me enterprise customers in the manufacturing industry"
- "Which golden customers are linked to multiple source systems?"

### Duplicate Management
- "How many potential duplicate customers are pending review?"
- "Show me the top 10 highest confidence match candidates"
- "Which customer pairs have matching phone numbers but different names?"
- "List all duplicate candidates from the last 7 days"
- "What is the average match score for auto-merged records?"

### Match Quality
- "What is our overall match rate?"
- "How many matches were auto-merged vs manually reviewed?"
- "Show me the match quality trend over the past month"
- "Which source system has the highest match rate?"
- "What percentage of matches required AI review?"

## Finance Questions

### Revenue Analytics
- "What is total revenue by master customer?"
- "Show me revenue breakdown between Salesforce and Oracle"
- "Which customers have revenue in both systems?"
- "What is the revenue reconciliation difference between systems?"
- "List the top 20 customers by combined revenue"

### Credit Management
- "Which customers are over their credit limit?"
- "Show me customers with high credit risk"
- "What is the total outstanding AR by customer tier?"
- "List customers with past due balances over 90 days"
- "What is the average credit utilization by industry?"

### AR Aging
- "What is the total AR aging by bucket?"
- "Which master customers have the most past due invoices?"
- "Show me AR aging trends over the past quarter"
- "What percentage of AR is past due by more than 30 days?"

## Marketing Questions

### Customer Segmentation
- "How many customers are in each revenue segment?"
- "Show me the breakdown of customers by industry"
- "What is the average revenue by company size?"
- "Which segments have the highest data quality scores?"
- "How many customers are in each state?"

### Campaign Targeting
- "How many customers are eligible for email campaigns?"
- "List marketing-qualified customers in the enterprise segment"
- "Show me customers with high completeness scores for targeting"
- "Which customers have opted out of email communications?"
- "How many unique customers can we target after deduplication?"

### Consent Management
- "What percentage of customers have email consent?"
- "How many customers have do-not-call flags?"
- "Show me consent status by source system"

## MDM Governance Questions

### Health Metrics
- "What is the current MDM health status?"
- "Show me the MDM dashboard KPIs"
- "What is our average data completeness score?"
- "How many golden records are high quality vs low quality?"
- "What percentage of golden records are linked to multiple sources?"

### Match Review
- "How many matches are pending review?"
- "What is the average time in the review queue?"
- "Show me AI-reviewed matches that were approved"
- "How many matches were rejected by stewards?"
- "What is the review queue backlog trend?"

### Data Quality
- "What is the completeness score by attribute?"
- "Which source system has the best data quality?"
- "Show me the data quality scorecard"
- "What percentage of records are missing phone numbers?"
- "How has data quality changed over the past month?"

### Cross-System Linking
- "What percentage of golden records are linked to both Salesforce and Oracle?"
- "How many cross-system duplicates were found?"
- "Show me the source system distribution for golden records"
- "What is the average number of source records per golden record?"

## Product MDM Questions

### Product Master
- "How many master products do we have?"
- "Show me products available from multiple suppliers"
- "What is the average price variance across suppliers?"
- "Which manufacturers have the most products?"
- "List products by category"

### Supplier Analysis
- "Which supplier has the most products?"
- "Show me products with matching MFG part numbers"
- "What is the cross-supplier match rate for products?"
- "List products available from Ferguson and HD Supply"

## Complex Questions

### Multi-Dimensional Analysis
- "Show me enterprise customers in Texas with revenue over $1M and high data quality"
- "Which industry segments have the most duplicate customers?"
- "What is the correlation between data quality and revenue accuracy?"
- "Show me customers with discrepancies between Salesforce and Oracle data"

### Trend Analysis
- "How has the match rate changed over the past 6 months?"
- "What is the trend in pending review queue size?"
- "Show me data quality improvements since last quarter"
- "How has the auto-merge rate improved over time?"

### Anomaly Detection
- "Which customers have unusually high revenue variance between systems?"
- "Show me golden records with data quality below threshold"
- "Identify customers with conflicting credit information"
- "Flag customers with suspicious match patterns"

---

## Using with Cortex Analyst

These questions can be asked directly in the MDM Dashboard or through SQL using the Cortex Analyst API:

```sql
SELECT SNOWFLAKE.CORTEX.COMPLETE(
    'llama3.1-70b',
    'Based on the MDM data, answer: What is our overall match rate?'
);
```

Or using the REST API:

```json
{
    "messages": [
        {"role": "user", "content": "What is our overall match rate?"}
    ],
    "semantic_view": "SEM_DEV.SEM_MDM.MDM_ANALYTICS"
}
```
