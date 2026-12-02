IF OBJECT_ID('Silver.api_exchange_rates', 'U') IS NOT NULL
    DROP TABLE Silver.api_exchange_rates;

CREATE TABLE Silver.api_exchange_rates (
    rate_date DATE,
    currency NVARCHAR(3),
    filled_rate DECIMAL(18, 6),
    rate DECIMAL(18, 6),
    load_date DATETIME2 DEFAULT GETDATE()
    
)


DECLARE @end_date DATE = (SELECT MAX(rate_date) FROM Bronze.api_exchange_rates);

WITH calender (rate_date) AS (
    SELECT MIN(rate_date) FROM Bronze.api_exchange_rates 
    UNION ALL
    SELECT DATEADD(DAY, 1, rate_date) FROM calender
    WHERE rate_date < @end_date

), currencies (currency) AS (
    SELECT DISTINCT currency FROM Bronze.api_exchange_rates
)

INSERT INTO Silver.api_exchange_rates (rate_date, currency, filled_rate, rate)

SELECT c.rate_date, cur.currency, 
(SELECT TOP 1 b1.rate FROM Bronze.api_exchange_rates AS b1
WHERE b1.currency = cur.currency AND b1.rate_date <= c.rate_date
ORDER BY b1.rate_date DESC) AS filled_rate,
b.rate FROM calender c
CROSS JOIN currencies AS cur
LEFT JOIN Bronze.api_exchange_rates AS b
    ON b.rate_date = c.rate_date 
    AND b.currency = cur.currency

OPTION (MAXRECURSION 0);


