IF OBJECT_ID('Bronze.api_exchange_rates', 'U') IS NOT NULL
    DROP TABLE Bronze.api_exchange_rates;

CREATE TABLE Bronze.api_exchange_rates (
    rate_date DATE,
    currency NVARCHAR(3),
    rate DECIMAL(18, 6),
    load_date DATETIME2 DEFAULT GETDATE()
)


