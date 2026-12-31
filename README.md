# E-Commerce Sales Analytics

[Повний опис українською](README_UA.md)

**Project 003 | PostgreSQL · SQL · Power BI · DAX**
## Power BI Dashboard

![E-Commerce Sales Dashboard](dashboard.png)
## Business Context

This project analyzes the sales performance of an online retailer between 1 December 2010 and 9 December 2011. The objective was to turn transaction-level data into an interactive management report that identifies revenue trends, key markets, best-selling products and the financial impact of cancellations.

## Data Preparation and Modeling

The reporting dataset contains 531,208 transaction rows after the applied cleaning and filtering rules. Data preparation was performed in PostgreSQL before importing the reporting views into Power BI.

- Classified sales, cancellations and non-product transactions.
- Applied deduplication and normalized product codes.
- Built a sales fact view and a calendar dimension with a one-to-many relationship.
- Validated financial balances, amount signs, missing values and calendar coverage.
- Reconciled the main Power BI measures against SQL results.

The reporting layer uses `public.retail_p003_fact_sales` and `public.retail_p003_dim_date`.

## Key Performance Indicators

| Metric | Full-period result |
| --- | ---: |
| Gross Sales | £10,247,219.32 |
| Net Sales | £9,771,318.16 |
| Cancellations | £475,901.16 |
| Cancellation Rate (by value) | 4.64% |
| Sales Orders | 19,773 |
| Identified Purchasing Customers | 4,334 |

Net sales are calculated as gross sales less the value of cancellations. The cancellation rate measures cancelled value relative to gross sales, not the proportion of cancelled orders. Orders and purchasing customers are counted from sales transactions; missing customer IDs are excluded from the customer count but not from financial totals.

## Dashboard

The Power BI report provides six KPI cards, monthly net sales, sales by country, a dynamic Top 10 product ranking by net sales and an interactive period filter. A separate text panel summarizes the full-period findings.

## Key Findings and Business Recommendations

| Finding | Recommended action |
| --- | --- |
| The United Kingdom accounts for 84.75% of net sales. | Assess geographic concentration risk and evaluate opportunities in other markets. |
| November 2011 recorded the highest monthly net sales, at £1.43M. | Use observed demand patterns as an input to inventory and capacity planning. |
| Cancellations represent £475.9K, or 4.64% of gross sales. | Investigate cancellation patterns by product, market and period. |
| 131,549 transaction rows (24.76%) have no customer ID. | Improve customer identification and disclose coverage limitations in customer-level analyses. |

## Data Quality and Limitations

The implemented SQL checks found no missing financial amounts, sign errors, balance discrepancies or unmatched sales dates. December 2011 covers only 1–9 December and should not be compared directly with complete months. The report measures sales, not profitability, because cost and margin data were not included in the analysis. The findings are descriptive and do not establish causality.

## Reproducing the Project

1. Prepare the Online Retail dataset in PostgreSQL and run the project's SQL transformations.
2. Create the sales fact and calendar views.
3. Open `Project_003_Ecommerce_Analytics.pbix` in Power BI Desktop.
4. Update the PostgreSQL connection settings for your environment if you need to refresh the imported data.

The imported report can be explored without refreshing its local PostgreSQL source.

## Tools and Skills

PostgreSQL · SQL · DBeaver · CTEs · Window Functions · Data Cleaning · Data Validation · Data Modeling · DAX · Power BI · Business Intelligence
