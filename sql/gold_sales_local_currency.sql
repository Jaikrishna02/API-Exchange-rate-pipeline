IF OBJECT_ID('Gold.fact_sales_in_local_currency', 'V') IS NOT NULL
    DROP VIEW Gold.fact_sales_in_local_currency;
GO
CREATE VIEW Gold.fact_sales_in_local_currency AS

    WITH customer_currency AS (
        SELECT country, customer_key, CASE
        WHEN country = 'Germany' THEN 'EUR'
        WHEN country = 'France' THEN 'EUR'
        WHEN country = 'United Kingdom' THEN 'GBP'
        WHEN country = 'Australia' THEN 'AUD'
        WHEN country = 'Canada' THEN 'CAD'
        WHEN country = 'America' THEN 'USD'
        ELSE 'USD'
    END AS currency FROM Gold.dim_customer
    )

    SELECT order_number, order_date, sales, cc.country, cc.currency, se.filled_rate, 

        CASE
            WHEN cc.currency = 'USD' THEN sales
            ELSE ROUND(sales * se.filled_rate, 2)
        END AS sales_in_local_currency

    FROM Gold.fact_sales AS ff

    LEFT JOIN customer_currency AS cc
        ON ff.customer_key = cc.customer_key

    LEFT JOIN Silver.api_exchange_rates AS se
        ON se.rate_date = ff.order_date AND se.currency = cc.currency


