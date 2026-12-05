SELECT *
FROM public.online_retail_ready
LIMIT 10;

-- PROJECT 003: E-Commerce Analytics
-- Step 01: Initial Data Audit

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT "InvoiceNo") AS total_invoices,
    COUNT(DISTINCT "CustomerID") AS total_customers,
    COUNT(DISTINCT "StockCode") AS total_products,
    COUNT(DISTINCT "Country") AS total_countries
FROM public.online_retail_ready;

-- Step 02: Missing Customer IDs

SELECT
    COUNT(*) AS total_rows,
    COUNT("CustomerID") AS identified_rows,
    COUNT(*) - COUNT("CustomerID") AS missing_customer_ids
FROM public.online_retail_ready;

-- Step 03: Customer ID completeness

SELECT
    COUNT(*) AS total_rows,
    COUNT(*) - COUNT("CustomerID") AS missing_ids,
    ROUND(
        100.0 * (COUNT(*) - COUNT("CustomerID"))
        / COUNT(*), 2
    ) AS missing_percent
FROM public.online_retail_ready;

-- Step 04: Duplicate Analysis

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT (
        "InvoiceNo",
        "StockCode",
        "Description",
        "Quantity",
        "InvoiceDate",
        "UnitPrice",
        "CustomerID",
        "Country"
    )) AS unique_rows
FROM public.online_retail_ready;

-- Step 05: Financial Impact of Duplicates

WITH duplicate_groups AS (
    SELECT
        "InvoiceNo",
        "StockCode",
        "Description",
        "Quantity",
        "InvoiceDate",
        "UnitPrice",
        "CustomerID",
        "Country",
        COUNT(*) AS copies
    FROM public.online_retail_ready
    GROUP BY
        "InvoiceNo",
        "StockCode",
        "Description",
        "Quantity",
        "InvoiceDate",
        "UnitPrice",
        "CustomerID",
        "Country"
    HAVING COUNT(*) > 1
)
SELECT
    SUM(copies - 1) AS duplicate_rows,
    ROUND(SUM(
        CASE
            WHEN "Quantity" > 0 AND "UnitPrice" > 0
            THEN (copies - 1) * "Quantity" * "UnitPrice"::numeric
            ELSE 0
        END
    ), 2) AS potential_overstatement_gbp
FROM duplicate_groups;
-- Step 06: Returns and Cancellations

SELECT
    COUNT(*) AS total_rows,
    COUNT(*) FILTER (
        WHERE "InvoiceNo" LIKE 'C%'
    ) AS cancellation_rows,
    COUNT(*) FILTER (
        WHERE "Quantity" < 0
    ) AS negative_quantity_rows,
    COUNT(*) FILTER (
        WHERE "InvoiceNo" LIKE 'C%'
        AND "Quantity" < 0
    ) AS overlap_rows
FROM public.online_retail_ready;

-- Step 07: Financial Impact of Cancellations
SELECT
    ROUND(SUM("Quantity" * "UnitPrice"::numeric)
        FILTER (
            WHERE "Quantity" > 0
            AND "UnitPrice" > 0
            AND "InvoiceNo" NOT LIKE 'C%'
        ), 2) AS gross_sales_gbp,
    ROUND(SUM(-"Quantity" * "UnitPrice"::numeric)
        FILTER (
            WHERE "InvoiceNo" LIKE 'C%'
            AND "Quantity" < 0
            AND "UnitPrice" > 0
        ), 2) AS cancellations_gbp,
    ROUND(COALESCE(SUM(-"Quantity" * "UnitPrice"::numeric)
        FILTER (
            WHERE "InvoiceNo" NOT LIKE 'C%'
            AND "Quantity" < 0
            AND "UnitPrice" > 0
        ), 0), 2) AS other_negative_gbp
FROM public.online_retail_ready;

-- Step 08: Price Quality Analysis
SELECT
    COUNT(*) FILTER (
        WHERE "UnitPrice" = 0
    ) AS zero_price_rows,
    COUNT(*) FILTER (
        WHERE "UnitPrice" < 0
    ) AS negative_price_rows,
    COUNT(*) FILTER (
        WHERE "UnitPrice" IS NULL
    ) AS missing_price_rows,
    COUNT(*) FILTER (
        WHERE "InvoiceNo" NOT LIKE 'C%'
        AND "Quantity" < 0
        AND "UnitPrice" = 0
    ) AS other_negative_zero_price_rows
FROM public.online_retail_ready;

-- Step 09: Negative Price Investigation
SELECT
    "InvoiceNo",
    "StockCode",
    "Description",
    "InvoiceDate",
    "Quantity",
    "UnitPrice",
    ROUND("Quantity" * "UnitPrice"::numeric, 2) AS amount_gbp,
    "CustomerID",
    "Country"
FROM public.online_retail_ready
WHERE "UnitPrice" < 0;

-- Step 10: Accounting Adjustments
SELECT
    "InvoiceNo",
    "StockCode",
    "Description",
    "InvoiceDate",
    "Quantity",
    "UnitPrice",
    ROUND("Quantity" * "UnitPrice"::numeric, 2) AS amount_gbp
FROM public.online_retail_ready
WHERE "InvoiceNo" LIKE 'A%'
    OR "StockCode" = 'B'
    OR "Description" ILIKE '%bad debt%'
ORDER BY "InvoiceNo";

-- Step 11: Transaction Classification
CREATE VIEW public.retail_p003_classified AS
SELECT
    *,
    "Quantity" * "UnitPrice"::numeric AS amount_gbp,
    CASE
        WHEN "InvoiceNo" LIKE 'A%'
          OR "StockCode" = 'B'
          OR "Description" ILIKE '%bad debt%'
        THEN 'accounting_adjustment'
        WHEN "Quantity" > 0
          AND "UnitPrice" > 0
          AND "InvoiceNo" NOT LIKE 'C%'
        THEN 'sale_candidate'
        WHEN "InvoiceNo" LIKE 'C%'
          AND "Quantity" < 0
          AND "UnitPrice" > 0
        THEN 'cancellation'
        WHEN "UnitPrice" = 0
        THEN 'zero_price'
        ELSE 'review'
    END AS transaction_type
FROM public.online_retail_ready;

-- Step 12: Transaction Classification Validation
SELECT
    transaction_type,
    COUNT(*) AS total_rows,
    ROUND(SUM(amount_gbp), 2) AS total_amount_gbp
FROM public.retail_p003_classified
GROUP BY transaction_type
ORDER BY total_rows DESC;

-- Step 13: Numeric Precision Audit
SELECT
    "InvoiceNo",
    pg_typeof("UnitPrice") AS price_data_type,
    "UnitPrice" AS original_price,
    "UnitPrice"::numeric AS price_numeric,
    "UnitPrice"::text::numeric AS price_from_text,
    amount_gbp
FROM public.retail_p003_classified
WHERE transaction_type = 'accounting_adjustment'
ORDER BY "InvoiceNo";

-- Step 14: Financial Precision Validation
SELECT
    transaction_type,
    COUNT(*) AS total_rows,
    COUNT(*) FILTER (
        WHERE "UnitPrice"::numeric
        <> "UnitPrice"::text::numeric
    ) AS changed_price_rows,
    ROUND(SUM(amount_gbp), 2) AS old_amount_gbp,
    ROUND(SUM(
        "Quantity" * "UnitPrice"::text::numeric
    ), 2) AS new_amount_gbp,
    ROUND(SUM(
        "Quantity" * "UnitPrice"::text::numeric
        - amount_gbp
    ), 2) AS difference_gbp
FROM public.retail_p003_classified
GROUP BY transaction_type
ORDER BY total_rows DESC;
-- Step 15: Financial Data Model
CREATE VIEW public.retail_p003_typed AS
SELECT
    "InvoiceNo",
    "StockCode",
    "Description",
    "Quantity",
    "InvoiceDate",
    "UnitPrice"::text::numeric AS "UnitPrice",
    "CustomerID",
    "Country",
    "Quantity" * "UnitPrice"::text::numeric AS amount_gbp,
    transaction_type
FROM public.retail_p003_classified;

-- Step 16: Financial Model Validation
SELECT
    transaction_type,
    pg_typeof("UnitPrice") AS price_data_type,
    COUNT(*) AS total_rows,
    ROUND(SUM(amount_gbp), 2) AS total_amount_gbp
FROM public.retail_p003_typed
GROUP BY transaction_type, pg_typeof("UnitPrice")
ORDER BY total_rows DESC;

-- Step 17: Non-Product Analysis
SELECT
    "StockCode",
    "Description",
    transaction_type,
    COUNT(*) AS total_rows,
    ROUND(SUM(amount_gbp), 2) AS total_amount_gbp
FROM public.retail_p003_typed
WHERE transaction_type IN ('sale_candidate', 'cancellation')
    AND (
        "StockCode" IS NULL
        OR TRIM("StockCode") !~ '^[0-9]{5}[A-Za-z]*$'
    )
GROUP BY
    "StockCode",
    "Description",
    transaction_type
ORDER BY ABS(SUM(amount_gbp)) DESC;

-- Step 18: Stock Code Classification Audit
SELECT
    "StockCode",
    STRING_AGG(DISTINCT "Description", '; ') AS descriptions,
    COUNT(*) AS total_rows,
    ROUND(COALESCE(SUM(amount_gbp)
        FILTER (WHERE transaction_type = 'sale_candidate'), 0), 2)
        AS positive_amount_gbp,
    ROUND(COALESCE(SUM(-amount_gbp)
        FILTER (WHERE transaction_type = 'cancellation'), 0), 2)
        AS negative_amount_gbp,
    ROUND(SUM(amount_gbp), 2) AS net_amount_gbp
FROM public.retail_p003_typed
WHERE transaction_type IN ('sale_candidate', 'cancellation')
    AND (
        "StockCode" IS NULL
        OR TRIM("StockCode") !~ '^[0-9]{5}[A-Za-z]*$'
    )
GROUP BY "StockCode"
ORDER BY SUM(ABS(amount_gbp)) DESC;

-- Step 19: Business Data Model
CREATE VIEW public.retail_p003_business AS
WITH normalized AS (
    SELECT
        *,
        UPPER(TRIM("StockCode")) AS stock_code_normalized
    FROM public.retail_p003_typed
)
SELECT
    *,
    CASE
        WHEN transaction_type = 'accounting_adjustment'
            THEN 'accounting_adjustment'
        WHEN stock_code_normalized IN ('AMAZONFEE', 'CRUK')
            THEN 'commission'
        WHEN stock_code_normalized IN ('DOT', 'POST', 'C2')
            THEN 'shipping'
        WHEN stock_code_normalized = 'BANK CHARGES'
            THEN 'bank_charges'
        WHEN stock_code_normalized = 'M'
            THEN 'manual_review'
        WHEN stock_code_normalized = 'D'
            THEN 'discount'
        WHEN stock_code_normalized = 'S'
            THEN 'samples'
        WHEN stock_code_normalized ~ '^GIFT_0001_[0-9]+$'
            THEN 'gift_voucher'
        WHEN stock_code_normalized ~ '^[0-9]{5}[A-Z]*$'
            OR stock_code_normalized IN (
                'DCGSSBOY', 'DCGSSGIRL',
                'DCGS0076', 'DCGS0004',
                'DCGS0069', 'DCGS0070',
                'DCGS0003', 'PADS'
            )
            THEN 'product_candidate'
        ELSE 'unclassified'
    END AS business_category
FROM normalized;

-- Step 20: Business Category Validation
SELECT
    business_category,
    COUNT(*) AS total_rows,
    ROUND(COALESCE(SUM(amount_gbp)
        FILTER (WHERE transaction_type = 'sale_candidate'), 0), 2)
        AS positive_amount_gbp,
    ROUND(COALESCE(SUM(-amount_gbp)
        FILTER (WHERE transaction_type = 'cancellation'), 0), 2)
        AS cancellation_amount_gbp,
    ROUND(SUM(amount_gbp), 2) AS net_amount_gbp
FROM public.retail_p003_business
GROUP BY business_category
ORDER BY total_rows DESC;

-- Step 21: Unclassified Transactions
SELECT
    "InvoiceNo",
    "StockCode",
    stock_code_normalized,
    "Description",
    "InvoiceDate",
    "Quantity",
    "UnitPrice",
    "CustomerID",
    transaction_type,
    amount_gbp
FROM public.retail_p003_business
WHERE business_category = 'unclassified'
ORDER BY "StockCode", "InvoiceDate";

-- Step 22: Deduplication Impact Analysis
WITH scenarios AS (
    SELECT 'original' AS scenario, *
    FROM public.retail_p003_business
    UNION ALL
    SELECT DISTINCT 'deduplicated' AS scenario, *
    FROM public.retail_p003_business
)
SELECT
    scenario,
    COUNT(*) AS total_rows,
    ROUND(SUM(amount_gbp) FILTER (
        WHERE business_category = 'product_candidate'
        AND transaction_type = 'sale_candidate'
    ), 2) AS gross_sales_gbp,
    ROUND(SUM(-amount_gbp) FILTER (
        WHERE business_category = 'product_candidate'
        AND transaction_type = 'cancellation'
    ), 2) AS cancellations_gbp,
    ROUND(SUM(amount_gbp) FILTER (
        WHERE business_category = 'product_candidate'
        AND transaction_type IN ('sale_candidate', 'cancellation')
    ), 2) AS net_sales_gbp
FROM scenarios
GROUP BY scenario
ORDER BY total_rows DESC;

-- Step 23: Deduplicated Analytical Model
CREATE VIEW public.retail_p003_deduplicated AS
SELECT DISTINCT
    *
FROM public.retail_p003_business;

-- Step 24: Clean Model Validation
SELECT
    COUNT(*) AS total_rows,
    ROUND(SUM(amount_gbp) FILTER (
        WHERE business_category = 'product_candidate'
        AND transaction_type = 'sale_candidate'
    ), 2) AS gross_sales_gbp,
    ROUND(SUM(-amount_gbp) FILTER (
        WHERE business_category = 'product_candidate'
        AND transaction_type = 'cancellation'
    ), 2) AS cancellations_gbp,
    ROUND(SUM(amount_gbp) FILTER (
        WHERE business_category = 'product_candidate'
        AND transaction_type IN ('sale_candidate', 'cancellation')
    ), 2) AS net_sales_gbp
FROM public.retail_p003_deduplicated;

-- Step 25: Executive Business KPI
WITH kpi AS (
    SELECT
        SUM(amount_gbp) FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS gross_sales,
        SUM(-amount_gbp) FILTER (
            WHERE transaction_type = 'cancellation'
        ) AS cancellations,
        COUNT(DISTINCT "InvoiceNo") FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS total_orders,
        COUNT(DISTINCT "CustomerID") FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS active_customers
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
)
SELECT
    ROUND(gross_sales, 2) AS gross_sales_gbp,
    ROUND(cancellations, 2) AS cancellations_gbp,
    ROUND(gross_sales - cancellations, 2) AS net_sales_gbp,
    total_orders,
    active_customers,
    ROUND(gross_sales / NULLIF(total_orders, 0), 2)
        AS average_order_value_gbp,
    ROUND(100.0 * cancellations / NULLIF(gross_sales, 0), 2)
        AS cancellation_rate_percent
FROM kpi;

-- Step 26: Monthly Sales Analysis
SELECT
    DATE_TRUNC('month', "InvoiceDate"::timestamp)::date
        AS sales_month,
    ROUND(COALESCE(SUM(amount_gbp) FILTER (
        WHERE transaction_type = 'sale_candidate'
    ), 0), 2) AS gross_sales_gbp,
    ROUND(COALESCE(SUM(-amount_gbp) FILTER (
        WHERE transaction_type = 'cancellation'
    ), 0), 2) AS cancellations_gbp,
    ROUND(SUM(amount_gbp), 2) AS net_sales_gbp,
    COUNT(DISTINCT "InvoiceNo") FILTER (
        WHERE transaction_type = 'sale_candidate'
    ) AS total_orders,
    COUNT(DISTINCT "CustomerID") FILTER (
        WHERE transaction_type = 'sale_candidate'
    ) AS active_customers
FROM public.retail_p003_deduplicated
WHERE business_category = 'product_candidate'
    AND transaction_type IN ('sale_candidate', 'cancellation')
GROUP BY sales_month
ORDER BY sales_month;

-- Step 27: Date Coverage Analysis
SELECT
    DATE_TRUNC('month', "InvoiceDate"::timestamp)::date
        AS sales_month,
    MIN("InvoiceDate"::timestamp)::date
        AS first_date,
    MAX("InvoiceDate"::timestamp)::date
        AS last_date,
    COUNT(DISTINCT "InvoiceDate"::timestamp::date)
        AS days_with_transactions,
    COUNT(*) AS total_rows
FROM public.online_retail_ready
GROUP BY sales_month
ORDER BY sales_month;

-- Step 28: Monthly Growth Analysis
WITH monthly_sales AS (
    SELECT
        DATE_TRUNC('month', "InvoiceDate"::timestamp)::date
            AS sales_month,
        SUM(amount_gbp) AS net_sales
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type IN ('sale_candidate', 'cancellation')
        AND "InvoiceDate"::timestamp >= '2011-01-01'
        AND "InvoiceDate"::timestamp < '2011-12-01'
    GROUP BY sales_month
),
monthly_comparison AS (
    SELECT
        sales_month,
        net_sales,
        LAG(net_sales) OVER (ORDER BY sales_month)
            AS previous_month_sales
    FROM monthly_sales
)
SELECT
    sales_month,
    ROUND(net_sales, 2) AS net_sales_gbp,
    ROUND(previous_month_sales, 2) AS previous_month_gbp,
    ROUND(net_sales - previous_month_sales, 2)
        AS difference_gbp,
    ROUND(
        100.0 * (net_sales - previous_month_sales)
        / NULLIF(previous_month_sales, 0), 2
    ) AS mom_growth_percent
FROM monthly_comparison
ORDER BY sales_month;

-- Step 29: Top 10 Product Analysis
SELECT
    stock_code_normalized AS product_code,
    STRING_AGG(DISTINCT "Description", ' / ')
        AS product_descriptions,
    ROUND(SUM(amount_gbp) FILTER (
        WHERE transaction_type = 'sale_candidate'
    ), 2) AS gross_sales_gbp,
    ROUND(COALESCE(SUM(-amount_gbp) FILTER (
        WHERE transaction_type = 'cancellation'
    ), 0), 2) AS cancellations_gbp,
    ROUND(SUM(amount_gbp), 2) AS net_sales_gbp,
    COUNT(DISTINCT "InvoiceNo") FILTER (
        WHERE transaction_type = 'sale_candidate'
    ) AS total_orders
FROM public.retail_p003_deduplicated
WHERE business_category = 'product_candidate'
    AND transaction_type IN ('sale_candidate', 'cancellation')
GROUP BY stock_code_normalized
ORDER BY gross_sales_gbp DESC NULLS LAST, product_code
LIMIT 10;

-- Step 30: ABC Product Analysis
WITH product_sales AS (
    SELECT
        stock_code_normalized AS product_code,
        SUM(amount_gbp) FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS gross_sales
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type = 'sale_candidate'
    GROUP BY stock_code_normalized
),
ranked_products AS (
    SELECT
        *,
        SUM(gross_sales) OVER () AS total_sales,
        SUM(gross_sales) OVER (
            ORDER BY gross_sales DESC, product_code
            ROWS BETWEEN UNBOUNDED PRECEDING
            AND CURRENT ROW
        ) AS cumulative_sales
    FROM product_sales
),
abc_classification AS (
    SELECT
        *,
        CASE
            WHEN cumulative_sales - gross_sales
                < total_sales * 0.80 THEN 'A'
            WHEN cumulative_sales - gross_sales
                < total_sales * 0.95 THEN 'B'
            ELSE 'C'
        END AS abc_category
    FROM ranked_products
)
SELECT
    abc_category,
    COUNT(*) AS total_products,
    ROUND(
        100.0 * COUNT(*) /
        SUM(COUNT(*)) OVER (), 2
    ) AS products_percent,
    ROUND(SUM(gross_sales), 2) AS gross_sales_gbp,
    ROUND(
        100.0 * SUM(gross_sales) /
        NULLIF(MAX(total_sales), 0), 2
    ) AS sales_percent
FROM abc_classification
GROUP BY abc_category
ORDER BY abc_category;

-- Step 31: Cancellation Anomaly Investigation
WITH ranked_transactions AS (
    SELECT
        stock_code_normalized AS product_code,
        "InvoiceNo",
        "InvoiceDate",
        "CustomerID",
        "Country",
        "Quantity",
        "UnitPrice",
        amount_gbp,
        transaction_type,
        ROW_NUMBER() OVER (
            PARTITION BY stock_code_normalized, transaction_type
            ORDER BY ABS(amount_gbp) DESC, "InvoiceNo"
        ) AS row_num
    FROM public.retail_p003_deduplicated
    WHERE stock_code_normalized IN ('23843', '23166')
        AND business_category = 'product_candidate'
        AND transaction_type IN ('sale_candidate', 'cancellation')
)
SELECT *
FROM ranked_transactions
WHERE row_num <= 3
ORDER BY product_code, transaction_type, row_num;

-- Step 32: Market Analysis
WITH country_sales AS (
    SELECT
        "Country" AS country,
        COALESCE(SUM(amount_gbp) FILTER (
            WHERE transaction_type = 'sale_candidate'
        ), 0) AS gross_sales,
        COALESCE(SUM(-amount_gbp) FILTER (
            WHERE transaction_type = 'cancellation'
        ), 0) AS cancellations,
        SUM(amount_gbp) AS net_sales,
        COUNT(DISTINCT "InvoiceNo") FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS total_orders,
        COUNT(DISTINCT "CustomerID") FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS active_customers
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type IN ('sale_candidate', 'cancellation')
    GROUP BY "Country"
)
SELECT
    country,
    ROUND(gross_sales, 2) AS gross_sales_gbp,
    ROUND(cancellations, 2) AS cancellations_gbp,
    ROUND(net_sales, 2) AS net_sales_gbp,
    total_orders,
    active_customers,
    ROUND(gross_sales / NULLIF(total_orders, 0), 2)
        AS average_order_value_gbp,
    ROUND(100.0 * cancellations /
        NULLIF(gross_sales, 0), 2)
        AS cancellation_rate_percent,
    ROUND(100.0 * net_sales /
        NULLIF(SUM(net_sales) OVER (), 0), 2)
        AS market_share_percent
FROM country_sales
ORDER BY net_sales DESC, country
LIMIT 10;

-- Step 33: Customer RFM Analysis
WITH customer_rfm AS (
    SELECT
        "CustomerID" AS customer_id,
        MAX("InvoiceDate"::timestamp::date) FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS last_purchase_date,
        COUNT(DISTINCT "InvoiceNo") FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS frequency_orders,
        SUM(amount_gbp) AS monetary_value
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type IN (
            'sale_candidate', 'cancellation'
        )
        AND "CustomerID" IS NOT NULL
    GROUP BY "CustomerID"
    HAVING COUNT(DISTINCT "InvoiceNo") FILTER (
        WHERE transaction_type = 'sale_candidate'
    ) > 0
)
SELECT
    customer_id,
    last_purchase_date,
    DATE '2011-12-10' - last_purchase_date
        AS recency_days,
    frequency_orders,
    ROUND(monetary_value, 2) AS monetary_gbp,
    COUNT(*) OVER () AS total_customers
FROM customer_rfm
ORDER BY monetary_value DESC, customer_id
LIMIT 10;

-- Step 34: RFM Data Quality Audit
WITH customer_rfm AS (
    SELECT
        "CustomerID" AS customer_id,
        COUNT(DISTINCT "InvoiceNo") FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS frequency_orders,
        SUM(amount_gbp) AS monetary_value
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type IN (
            'sale_candidate', 'cancellation'
        )
        AND "CustomerID" IS NOT NULL
    GROUP BY "CustomerID"
    HAVING COUNT(DISTINCT "InvoiceNo") FILTER (
        WHERE transaction_type = 'sale_candidate'
    ) > 0
)
SELECT
    COUNT(*) AS total_customers,
    COUNT(*) FILTER (
        WHERE monetary_value > 0
    ) AS positive_customers,
    COUNT(*) FILTER (
        WHERE monetary_value = 0
    ) AS zero_value_customers,
    COUNT(*) FILTER (
        WHERE monetary_value < 0
    ) AS negative_customers,
    COUNT(*) FILTER (
        WHERE frequency_orders = 1
    ) AS single_order_customers,
    COUNT(*) FILTER (
        WHERE frequency_orders > 1
    ) AS repeat_order_customers,
    ROUND(SUM(monetary_value), 2)
        AS total_customer_revenue_gbp
FROM customer_rfm;

-- Step 35: RFM Scoring Analysis
WITH customer_rfm AS (
    SELECT
        "CustomerID" AS customer_id,
        DATE '2011-12-10' -
        MAX("InvoiceDate"::timestamp::date) FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS recency_days,
        COUNT(DISTINCT "InvoiceNo") FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS frequency_orders,
        SUM(amount_gbp) AS monetary_value
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type IN (
            'sale_candidate', 'cancellation'
        )
        AND "CustomerID" IS NOT NULL
    GROUP BY "CustomerID"
    HAVING COUNT(DISTINCT "InvoiceNo") FILTER (
        WHERE transaction_type = 'sale_candidate'
    ) > 0
),
rfm_scores AS (
    SELECT
        *,
        NTILE(5) OVER (
            ORDER BY recency_days DESC, customer_id
        ) AS r_score,
        NTILE(5) OVER (
            ORDER BY frequency_orders ASC, customer_id
        ) AS f_score,
        NTILE(5) OVER (
            ORDER BY monetary_value ASC, customer_id
        ) AS m_score
    FROM customer_rfm
    WHERE monetary_value > 0
),
score_distribution AS (
    SELECT
        'Recency' AS metric,
        r_score AS score,
        recency_days AS metric_value
    FROM rfm_scores
    UNION ALL
    SELECT
        'Frequency',
        f_score,
        frequency_orders
    FROM rfm_scores
    UNION ALL
    SELECT
        'Monetary',
        m_score,
        monetary_value
    FROM rfm_scores
)
SELECT
    metric,
    score,
    COUNT(*) AS total_customers,
    ROUND(MIN(metric_value), 2) AS min_value,
    ROUND(MAX(metric_value), 2) AS max_value
FROM score_distribution
GROUP BY metric, score
ORDER BY metric, score;

-- Step 36: Customer RFM Model
CREATE VIEW public.retail_p003_rfm AS
WITH customer_rfm AS (
    SELECT
        "CustomerID" AS customer_id,
        DATE '2011-12-10' -
        MAX("InvoiceDate"::timestamp::date) FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS recency_days,
        COUNT(DISTINCT "InvoiceNo") FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS frequency_orders,
        SUM(amount_gbp) AS monetary_value
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type IN (
            'sale_candidate', 'cancellation'
        )
        AND "CustomerID" IS NOT NULL
    GROUP BY "CustomerID"
    HAVING COUNT(DISTINCT "InvoiceNo") FILTER (
        WHERE transaction_type = 'sale_candidate'
    ) > 0
)
SELECT
    *,
    CASE
        WHEN monetary_value <= 0 THEN NULL
        WHEN recency_days <= 14 THEN 5
        WHEN recency_days <= 33 THEN 4
        WHEN recency_days <= 72 THEN 3
        WHEN recency_days <= 180 THEN 2
        ELSE 1
    END AS r_score,
    CASE
        WHEN monetary_value <= 0 THEN NULL
        WHEN frequency_orders >= 6 THEN 5
        WHEN frequency_orders >= 4 THEN 4
        WHEN frequency_orders = 3 THEN 3
        WHEN frequency_orders = 2 THEN 2
        ELSE 1
    END AS f_score,
    CASE
        WHEN monetary_value <= 0 THEN NULL
        WHEN monetary_value >= 2000 THEN 5
        WHEN monetary_value >= 1000 THEN 4
        WHEN monetary_value >= 500 THEN 3
        WHEN monetary_value >= 250 THEN 2
        ELSE 1
    END AS m_score,
    CASE
        WHEN monetary_value <= 0
            THEN 'financial_review'
        ELSE 'eligible'
    END AS rfm_status
FROM customer_rfm;

-- Step 37: RFM Model Validation
SELECT
    rfm_status,
    COUNT(*) AS total_customers,
    COUNT(DISTINCT customer_id) AS unique_customers,
    COUNT(*) FILTER (
        WHERE r_score BETWEEN 1 AND 5
        AND f_score BETWEEN 1 AND 5
        AND m_score BETWEEN 1 AND 5
    ) AS valid_scores,
    COUNT(*) FILTER (
        WHERE r_score IS NULL
        AND f_score IS NULL
        AND m_score IS NULL
    ) AS unscored_customers,
    ROUND(SUM(monetary_value), 2) AS net_sales_gbp
FROM public.retail_p003_rfm
GROUP BY rfm_status
ORDER BY total_customers DESC;

-- Step 38: Customer Segmentation
WITH customer_segments AS (
    SELECT
        *,
        CASE
            WHEN rfm_status = 'financial_review'
                THEN 'Financial Review'
            WHEN r_score >= 4
                AND f_score >= 4
                AND m_score >= 4
                THEN 'Champions'
            WHEN r_score <= 2
                AND (f_score >= 4 OR m_score >= 4)
                THEN 'At Risk'
            WHEN r_score = 1
                THEN 'Lost Customers'
            WHEN r_score >= 3 AND f_score >= 4
                THEN 'Loyal Customers'
            WHEN r_score >= 4
                AND f_score BETWEEN 2 AND 3
                THEN 'Potential Loyalists'
            WHEN r_score = 5 AND f_score = 1
                THEN 'New Customers'
            ELSE 'Regular Customers'
        END AS customer_segment
    FROM public.retail_p003_rfm
)
SELECT
    customer_segment,
    COUNT(*) AS total_customers,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2
    ) AS customers_percent,
    ROUND(SUM(monetary_value), 2) AS net_sales_gbp,
    ROUND(AVG(monetary_value), 2) AS avg_customer_value_gbp,
    ROUND(AVG(recency_days), 1) AS avg_recency_days,
    ROUND(AVG(frequency_orders), 2) AS avg_frequency
FROM customer_segments
GROUP BY customer_segment
ORDER BY total_customers DESC;

-- Step 39: Customer Segmentation View
CREATE VIEW public.retail_p003_segments AS
SELECT
    *,
    CASE
        WHEN rfm_status = 'financial_review'
            THEN 'Financial Review'
        WHEN r_score >= 4
            AND f_score >= 4
            AND m_score >= 4
            THEN 'Champions'
        WHEN r_score <= 2
            AND (f_score >= 4 OR m_score >= 4)
            THEN 'At Risk'
        WHEN r_score = 1
            THEN 'Lost Customers'
        WHEN r_score >= 3 AND f_score >= 4
            THEN 'Loyal Customers'
        WHEN r_score >= 4
            AND f_score BETWEEN 2 AND 3
            THEN 'Potential Loyalists'
        WHEN r_score = 5 AND f_score = 1
            THEN 'New Customers'
        ELSE 'Regular Customers'
    END AS customer_segment
FROM public.retail_p003_rfm;
-- Step 40: Customer Revenue Reconciliation
WITH revenue_coverage AS (
    SELECT
        t."CustomerID",
        t.amount_gbp,
        t.transaction_type,
        CASE
            WHEN t."CustomerID" IS NULL
                THEN 'missing_customer_id'
            WHEN s.customer_id IS NULL
                THEN 'identified_outside_rfm'
            ELSE 'included_in_rfm'
        END AS rfm_coverage
    FROM public.retail_p003_deduplicated AS t
    LEFT JOIN public.retail_p003_segments AS s
        ON t."CustomerID" = s.customer_id
    WHERE t.business_category = 'product_candidate'
        AND t.transaction_type IN (
            'sale_candidate', 'cancellation'
        )
)
SELECT
    rfm_coverage,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT "CustomerID") AS total_customers,
    ROUND(COALESCE(SUM(amount_gbp) FILTER (
        WHERE transaction_type = 'sale_candidate'
    ), 0), 2) AS gross_sales_gbp,
    ROUND(COALESCE(SUM(-amount_gbp) FILTER (
        WHERE transaction_type = 'cancellation'
    ), 0), 2) AS cancellations_gbp,
    ROUND(SUM(amount_gbp), 2) AS net_sales_gbp,
    ROUND(
        100.0 * SUM(amount_gbp) /
        NULLIF(SUM(SUM(amount_gbp)) OVER (), 0), 2
    ) AS revenue_percent
FROM revenue_coverage
GROUP BY rfm_coverage
ORDER BY net_sales_gbp DESC;

-- Step 41: Customer Cohort Formation
WITH first_purchase AS (
    SELECT
        "CustomerID" AS customer_id,
        MIN("InvoiceDate"::timestamp)
            AS first_purchase_date
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type = 'sale_candidate'
        AND "CustomerID" IS NOT NULL
    GROUP BY "CustomerID"
),
customer_cohorts AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', first_purchase_date)::date
            AS cohort_month
    FROM first_purchase
)
SELECT
    cohort_month,
    COUNT(*) AS cohort_customers,
    ROUND(
        100.0 * COUNT(*) /
        SUM(COUNT(*)) OVER (), 2
    ) AS cohort_percent,
    SUM(COUNT(*)) OVER () AS total_customers
FROM customer_cohorts
GROUP BY cohort_month
ORDER BY cohort_month;

-- Step 42: Cohort Index and Customer Retention
WITH monthly_activity AS (
    SELECT DISTINCT
        "CustomerID" AS customer_id,
        DATE_TRUNC('month', "InvoiceDate"::timestamp)::date
            AS activity_month
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type = 'sale_candidate'
        AND "CustomerID" IS NOT NULL
),
customer_cohorts AS (
    SELECT
        customer_id,
        activity_month,
        MIN(activity_month) OVER (
            PARTITION BY customer_id
        ) AS cohort_month
    FROM monthly_activity
),
cohort_indexed AS (
    SELECT
        customer_id,
        cohort_month,
        activity_month,
        (
            (EXTRACT(YEAR FROM activity_month) -
             EXTRACT(YEAR FROM cohort_month)) * 12
            + EXTRACT(MONTH FROM activity_month)
            - EXTRACT(MONTH FROM cohort_month)
        )::integer AS cohort_index
    FROM customer_cohorts
),
cohort_counts AS (
    SELECT
        cohort_month,
        activity_month,
        cohort_index,
        COUNT(*) AS active_customers
    FROM cohort_indexed
    GROUP BY cohort_month, activity_month, cohort_index
),
retention AS (
    SELECT
        *,
        FIRST_VALUE(active_customers) OVER (
            PARTITION BY cohort_month
            ORDER BY cohort_index
        ) AS cohort_size
    FROM cohort_counts
)
SELECT
    cohort_month,
    activity_month,
    cohort_index,
    cohort_size,
    active_customers,
    ROUND(
        100.0 * active_customers /
        NULLIF(cohort_size, 0), 2
    ) AS retention_percent,
    CASE
        WHEN activity_month = DATE '2011-12-01'
            THEN 'partial_month'
        WHEN activity_month = DATE '2010-12-01'
            THEN 'start_boundary'
        ELSE 'comparison_month'
    END AS period_status
FROM retention
ORDER BY cohort_month, cohort_index;

-- Step 43: Complete Cohort Matrix
WITH monthly_activity AS (
    SELECT DISTINCT
        "CustomerID" AS customer_id,
        DATE_TRUNC('month', "InvoiceDate"::timestamp)::date
            AS activity_month
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type = 'sale_candidate'
        AND "CustomerID" IS NOT NULL
),
customer_cohorts AS (
    SELECT
        customer_id,
        activity_month,
        MIN(activity_month) OVER (
            PARTITION BY customer_id
        ) AS cohort_month
    FROM monthly_activity
),
cohort_counts AS (
    SELECT
        cohort_month,
        activity_month,
        COUNT(*) AS active_customers
    FROM customer_cohorts
    GROUP BY cohort_month, activity_month
),
cohort_sizes AS (
    SELECT
        cohort_month,
        active_customers AS cohort_size
    FROM cohort_counts
    WHERE activity_month = cohort_month
),
calendar_grid AS (
    SELECT
        s.cohort_month,
        s.cohort_size,
        g.cohort_index,
        (
            s.cohort_month +
            g.cohort_index * INTERVAL '1 month'
        )::date AS activity_month
    FROM cohort_sizes AS s
    CROSS JOIN GENERATE_SERIES(0, 12)
        AS g(cohort_index)
),
complete_matrix AS (
    SELECT
        g.*,
        CASE
            WHEN g.activity_month <= DATE '2011-12-01'
                THEN COALESCE(c.active_customers, 0)
            ELSE NULL
        END AS active_customers,
        CASE
            WHEN g.activity_month > DATE '2011-12-01'
                THEN 'not_observed'
            WHEN g.activity_month = DATE '2011-12-01'
                THEN 'partial_month'
            WHEN g.activity_month = DATE '2010-12-01'
                THEN 'start_boundary'
            ELSE 'comparison_month'
        END AS period_status
    FROM calendar_grid AS g
    LEFT JOIN cohort_counts AS c
        ON g.cohort_month = c.cohort_month
        AND g.activity_month = c.activity_month
)
SELECT
    cohort_month,
    activity_month,
    cohort_index,
    cohort_size,
    active_customers,
    ROUND(
        100.0 * active_customers /
        NULLIF(cohort_size, 0), 2
    ) AS retention_percent,
    period_status
FROM complete_matrix
ORDER BY cohort_month, cohort_index;

-- Step 44: Cohort Retention View
CREATE VIEW public.retail_p003_cohort_retention AS
WITH monthly_activity AS (
    SELECT DISTINCT
        "CustomerID" AS customer_id,
        DATE_TRUNC('month', "InvoiceDate"::timestamp)::date
            AS activity_month
    FROM public.retail_p003_deduplicated
    WHERE business_category = 'product_candidate'
        AND transaction_type = 'sale_candidate'
        AND "CustomerID" IS NOT NULL
),
customer_cohorts AS (
    SELECT
        customer_id,
        activity_month,
        MIN(activity_month) OVER (
            PARTITION BY customer_id
        ) AS cohort_month
    FROM monthly_activity
),
cohort_counts AS (
    SELECT
        cohort_month,
        activity_month,
        COUNT(*) AS active_customers
    FROM customer_cohorts
    GROUP BY cohort_month, activity_month
),
cohort_sizes AS (
    SELECT
        cohort_month,
        active_customers AS cohort_size
    FROM cohort_counts
    WHERE activity_month = cohort_month
),
calendar_grid AS (
    SELECT
        s.cohort_month,
        s.cohort_size,
        g.cohort_index,
        (
            s.cohort_month +
            g.cohort_index * INTERVAL '1 month'
        )::date AS activity_month
    FROM cohort_sizes AS s
    CROSS JOIN GENERATE_SERIES(0, 12)
        AS g(cohort_index)
),
complete_matrix AS (
    SELECT
        g.*,
        CASE
            WHEN g.activity_month <= DATE '2011-12-01'
                THEN COALESCE(c.active_customers, 0)
            ELSE NULL
        END AS active_customers,
        CASE
            WHEN g.activity_month > DATE '2011-12-01'
                THEN 'not_observed'
            WHEN g.activity_month = DATE '2011-12-01'
                THEN 'partial_month'
            WHEN g.activity_month = DATE '2010-12-01'
                THEN 'start_boundary'
            ELSE 'comparison_month'
        END AS period_status
    FROM calendar_grid AS g
    LEFT JOIN cohort_counts AS c
        ON g.cohort_month = c.cohort_month
        AND g.activity_month = c.activity_month
)
SELECT
    cohort_month,
    activity_month,
    cohort_index,
    cohort_size,
    active_customers,
    ROUND(
        100.0 * active_customers /
        NULLIF(cohort_size, 0), 2
    ) AS retention_percent,
    period_status
FROM complete_matrix;

-- Step 45: Cohort Model Quality Control
WITH audit AS (
    SELECT
        COUNT(*) AS total_rows,
        COUNT(DISTINCT cohort_month) AS total_cohorts,
        COUNT(DISTINCT (cohort_month, cohort_index))
            AS unique_combinations,
        COUNT(*) FILTER (
            WHERE period_status <> 'not_observed'
        ) AS observed_rows,
        COUNT(*) FILTER (
            WHERE period_status = 'not_observed'
        ) AS not_observed_rows,
        COUNT(*) FILTER (
            WHERE period_status = 'partial_month'
        ) AS partial_month_rows,
        SUM(cohort_size) FILTER (
            WHERE cohort_index = 0
        ) AS total_customers,
        COUNT(*) FILTER (
            WHERE cohort_index = 0
                AND retention_percent = 100
                AND active_customers = cohort_size
        ) AS valid_m0_rows,
        COUNT(*) FILTER (
            WHERE period_status <> 'not_observed'
                AND (
                    retention_percent IS NULL
                    OR retention_percent NOT BETWEEN 0 AND 100
                    OR active_customers IS NULL
                    OR active_customers NOT BETWEEN 0 AND cohort_size
                    OR retention_percent IS DISTINCT FROM
                        ROUND(100.0 * active_customers /
                            NULLIF(cohort_size, 0), 2)
                )
        ) AS invalid_retention_rows,
        COUNT(*) FILTER (
            WHERE period_status = 'not_observed'
                AND (
                    retention_percent IS NOT NULL
                    OR active_customers IS NOT NULL
                )
        ) AS invalid_future_rows
    FROM public.retail_p003_cohort_retention
)
SELECT
    check_name,
    expected_value,
    actual_value,
    CASE
        WHEN expected_value = actual_value THEN 'PASS'
        ELSE 'FAIL'
    END AS check_status
FROM audit
CROSS JOIN LATERAL (
    VALUES
        ('01. Total rows', 169, total_rows),
        ('02. Total cohorts', 13, total_cohorts),
        ('03. Unique combinations', 169, unique_combinations),
        ('04. Observed rows', 91, observed_rows),
        ('05. Not observed rows', 78, not_observed_rows),
        ('06. Partial month rows', 13, partial_month_rows),
        ('07. Total customers', 4334, total_customers),
        ('08. Valid M0 rows', 13, valid_m0_rows),
        ('09. Invalid retention', 0, invalid_retention_rows),
        ('10. Invalid future rows', 0, invalid_future_rows)
) AS checks(check_name, expected_value, actual_value)
ORDER BY check_name;

CREATE OR REPLACE VIEW public.retail_p003_fact_sales AS
SELECT
    "InvoiceNo" AS invoice_no,
    stock_code_normalized AS product_code,
    "Description" AS product_description,
    "InvoiceDate"::timestamp AS invoice_timestamp,
    "InvoiceDate"::date AS sales_date,
    DATE_TRUNC('month', "InvoiceDate"::timestamp)::date AS sales_month,
    "CustomerID" AS customer_id,
    "Country" AS country,
    "Quantity" AS quantity,
    "UnitPrice" AS unit_price_gbp,
    transaction_type,
    CASE
        WHEN transaction_type = 'sale_candidate'
        THEN amount_gbp
        ELSE 0
    END AS gross_sales_gbp,
    CASE
        WHEN transaction_type = 'cancellation'
        THEN -amount_gbp
        ELSE 0
    END AS cancellations_gbp,
    amount_gbp AS net_sales_gbp
FROM public.retail_p003_deduplicated
WHERE business_category = 'product_candidate'
    AND transaction_type IN ('sale_candidate', 'cancellation');

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT invoice_no) AS total_invoices,
    COUNT(DISTINCT customer_id) AS total_customers,
    ROUND(SUM(gross_sales_gbp)::numeric, 2) AS gross_sales,
    ROUND(SUM(cancellations_gbp)::numeric, 2) AS cancellations,
    ROUND(SUM(net_sales_gbp)::numeric, 2) AS net_sales,
    ROUND(
        100.0 * SUM(cancellations_gbp)::numeric
        / NULLIF(SUM(gross_sales_gbp)::numeric, 0), 2
    ) AS cancellation_rate_pct
FROM public.retail_p003_fact_sales;
SELECT
    transaction_type,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT invoice_no) AS total_invoices,
    COUNT(DISTINCT customer_id) AS total_customers,
    ROUND(SUM(net_sales_gbp)::numeric, 2) AS total_amount
FROM public.retail_p003_fact_sales
GROUP BY transaction_type
ORDER BY transaction_type;

SELECT
    COUNT(*) FILTER (
        WHERE gross_sales_gbp IS NULL
           OR cancellations_gbp IS NULL
           OR net_sales_gbp IS NULL
    ) AS missing_amounts,
    COUNT(*) FILTER (
        WHERE ROUND(
            (gross_sales_gbp - cancellations_gbp - net_sales_gbp)::numeric, 2
        ) <> 0
    ) AS balance_errors,
    COUNT(*) FILTER (
        WHERE gross_sales_gbp < 0
           OR cancellations_gbp < 0
    ) AS sign_errors,
    COUNT(*) FILTER (
        WHERE customer_id IS NULL
    ) AS missing_customer_rows
FROM public.retail_p003_fact_sales;

CREATE OR REPLACE VIEW public.retail_p003_dim_date AS
WITH date_bounds AS (
    SELECT
        DATE_TRUNC('year', MIN(sales_date)::timestamp) AS start_date,
        DATE_TRUNC('year', MAX(sales_date)::timestamp)
            + INTERVAL '1 year'
            - INTERVAL '1 day' AS end_date
    FROM public.retail_p003_fact_sales
)
SELECT
    calendar_day::date AS date_key,
    EXTRACT(YEAR FROM calendar_day)::int AS year,
    EXTRACT(QUARTER FROM calendar_day)::int AS quarter,
    EXTRACT(MONTH FROM calendar_day)::int AS month_number,
    TO_CHAR(calendar_day, 'FMMonth') AS month_name,
    TO_CHAR(calendar_day, 'YYYY-MM') AS year_month,
    EXTRACT(DAY FROM calendar_day)::int AS day_of_month,
    EXTRACT(ISODOW FROM calendar_day)::int AS day_of_week,
    TO_CHAR(calendar_day, 'FMDay') AS day_name
FROM date_bounds
CROSS JOIN LATERAL GENERATE_SERIES(
    start_date,
    end_date,
    INTERVAL '1 day'
) AS g(calendar_day);
SELECT
    MIN(date_key) AS first_date,
    MAX(date_key) AS last_date,
    COUNT(*) AS total_days,
    COUNT(DISTINCT date_key) AS unique_days,
    COUNT(date_key) - COUNT(DISTINCT date_key) AS duplicate_days,
    COUNT(*) FILTER (
        WHERE date_key IS NULL
    ) AS null_dates,
    MAX(date_key) - MIN(date_key) + 1
        - COUNT(DISTINCT date_key) AS missing_days
FROM public.retail_p003_dim_date;

SELECT
    COUNT(*) AS total_joined_rows,
    COUNT(d.date_key) AS matched_rows,
    COUNT(*) FILTER (
        WHERE f.sales_date IS NULL
    ) AS null_sales_dates,
    COUNT(*) FILTER (
        WHERE f.sales_date IS NOT NULL
            AND d.date_key IS NULL
    ) AS unmatched_rows,
    MIN(f.sales_date) AS first_sales_date,
    MAX(f.sales_date) AS last_sales_date
FROM public.retail_p003_fact_sales AS f
LEFT JOIN public.retail_p003_dim_date AS d
    ON f.sales_date = d.date_key;
CREATE OR REPLACE VIEW public.retail_p003_dim_product AS
WITH product_names AS (
    SELECT
        product_code,
        NULLIF(TRIM(product_description), '') AS product_description,
        COUNT(*) AS name_count
    FROM public.retail_p003_fact_sales
    WHERE product_code IS NOT NULL
    GROUP BY 1, 2
)
SELECT DISTINCT ON (product_code)
    product_code,
    product_description
FROM product_names
ORDER BY product_code,
    (product_description IS NULL),
    name_count DESC,
    product_description;
CREATE OR REPLACE VIEW public.retail_p003_dim_customer AS
SELECT DISTINCT
    customer_id
FROM public.retail_p003_fact_sales
WHERE customer_id IS NOT NULL;
CREATE OR REPLACE VIEW public.retail_p003_dim_country AS
SELECT DISTINCT
    country
FROM public.retail_p003_fact_sales
WHERE country IS NOT NULL
    AND TRIM(country) <> '';

SELECT
    'Dim Product' AS dimension,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT product_code) AS unique_keys
FROM public.retail_p003_dim_product
UNION ALL
SELECT
    'Dim Customer',
    COUNT(*),
    COUNT(DISTINCT customer_id)
FROM public.retail_p003_dim_customer
UNION ALL
SELECT
    'Dim Country',
    COUNT(*),
    COUNT(DISTINCT country)
FROM public.retail_p003_dim_country;
WITH monthly AS (
    SELECT
        sales_month,
        SUM(gross_sales_gbp)::numeric AS gross_sales,
        SUM(cancellations_gbp)::numeric AS cancellations,
        SUM(net_sales_gbp)::numeric AS net_sales,
        COUNT(DISTINCT invoice_no) FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS sales_orders,
        COUNT(DISTINCT customer_id) FILTER (
            WHERE transaction_type = 'sale_candidate'
        ) AS purchasing_customers
    FROM public.retail_p003_fact_sales
    GROUP BY sales_month
)
SELECT
    sales_month,
    ROUND(gross_sales, 2) AS gross_sales,
    ROUND(cancellations, 2) AS cancellations,
    ROUND(net_sales, 2) AS net_sales,
    sales_orders,
    purchasing_customers,
    ROUND(gross_sales / NULLIF(sales_orders, 0), 2) AS gross_aov,
    ROUND(
        (net_sales / NULLIF(
            LAG(net_sales) OVER (ORDER BY sales_month), 0
        ) - 1) * 100, 2
    ) AS mom_growth_pct
FROM monthly
ORDER BY sales_month;

WITH sales_summary AS (
    SELECT
        CASE
            WHEN GROUPING(country) = 0 THEN 'Country'
            ELSE 'Product'
        END AS segment,
        CASE
            WHEN GROUPING(country) = 0 THEN country::text
            ELSE product_code::text
        END AS segment_key,
        CASE
            WHEN GROUPING(product_code) = 0
            THEN MIN(NULLIF(TRIM(product_description), ''))
        END AS product_name,
        SUM(net_sales_gbp)::numeric AS net_sales
    FROM public.retail_p003_fact_sales
    GROUP BY GROUPING SETS (
        (country),
        (product_code)
    )
),
ranked AS (
    SELECT
        segment,
        segment_key,
        product_name,
        ROUND(net_sales, 2) AS net_sales,
        ROUND(
            100.0 * net_sales / NULLIF(
                SUM(net_sales) OVER (PARTITION BY segment), 0
            ), 2
        ) AS sales_share_pct,
        ROW_NUMBER() OVER (
            PARTITION BY segment
            ORDER BY net_sales DESC, segment_key
        ) AS sales_rank
    FROM sales_summary
)
SELECT *
FROM ranked
WHERE sales_rank <= 10
ORDER BY segment, sales_rank;