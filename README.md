# Exchange Rate Pipeline

An end-to-end pipeline that pulls daily exchange rates from a public REST API into my SQL Server data warehouse and uses them to show each sale in the **customer's local currency**.

It's an **extension of my [Medallion data warehouse](https://github.com/Jaikrishna02/Sales-data-analysis)** (bronze → silver → gold, star schema) and writes into the same `DataWarehouse` database. In that warehouse all sales are stored in USD, so a German customer's revenue can't be read in euros. This project adds the missing piece.

```
Frankfurter API (ECB rates)
        │  Python: requests + pandas
        ▼
Bronze.api_exchange_rates        raw rates, business days only
        │  SQL: calendar + forward fill
        ▼
Silver.api_exchange_rates        one rate per calendar day per currency
        │  SQL: join with warehouse sales + customers
        ▼
Gold.fact_sales_in_local_currency    every sale in USD and in local currency
        │
        ▼
Power BI
```

## Data source

[Frankfurter](https://frankfurter.dev): a free, open API that serves the reference rates published by the **European Central Bank**. No API key is needed.

- Base currency: **USD** (the warehouse's currency)
- Currencies: **EUR, GBP, AUD, CAD**, one for each customer country in the warehouse
- Period: **2010-12-29 → today**, which covers all orders in the warehouse

## Pipeline steps

### 1. Extract and load to bronze: `src/fetch_rates.py`
- Calls the API for the whole period in a single request (`/v1/{start}..{end}?base=USD&symbols=...`) and stops on HTTP errors (`raise_for_status`).
- The API returns JSON shaped as `{date: {currency: rate}}`. That's **wide** data, so it's reshaped with `pd.melt` into a **long** table: `rate_date | currency | rate`.
- Loads into `Bronze.api_exchange_rates` with SQLAlchemy + pyodbc (Windows authentication).
- **Full reload:** `TRUNCATE` and insert run inside **one transaction** (`engine.begin()`). Re-running the script never creates duplicates, and a failed insert also rolls back the truncate.
- A `load_date` column is filled automatically by SQL Server (`DEFAULT GETDATE()`).

### 2. Clean in silver: `sql/silver_exchange_rates.sql`
The ECB publishes rates on **business days only**, but customers also order on weekends and holidays. Joining sales directly to bronze would leave those orders without a rate.

- A **recursive CTE** generates every calendar date between the first and last rate.
- It's **cross joined** with the distinct currencies, giving one row per date × currency.
- **Forward fill:** a correlated subquery (`TOP 1 … ORDER BY rate_date DESC`) takes the most recent published rate on or before each date.
- The original value is kept next to the filled one (`rate` vs `filled_rate`), so you can see which days were imputed.

Result: 16,292 business-day rates → **23,244** rows (5,811 days × 4 currencies), with no gaps.

### 3. Business layer in gold: `sql/gold_sales_local_currency.sql`
View `Gold.fact_sales_in_local_currency`:
- maps each customer's country to a currency (`CASE`: Germany/France → EUR, United Kingdom → GBP, Australia → AUD, Canada → CAD, America → USD; unknown country → USD)
- joins `Gold.fact_sales` → `Gold.dim_customer` → silver rates on **order date and currency**
- `sales_in_local_currency`: USD sales stay unchanged; all others are `ROUND(sales × filled_rate, 2)`

`LEFT JOIN`s make sure no sale is lost. The view returns exactly as many rows as `fact_sales` (60,398).

### 4. Checks: `sql/checks.sql`
Row counts and samples for each layer.

## Data quality notes

- **Re-runs are safe:** running the load twice gives the same row count, and only `load_date` changes.
- **No gaps in silver:** the calendar starts on the first published rate, so every day has an earlier rate to fill from.
- **12 sales have no local amount (NULL).** Their order date is missing in the source data, so no rate can be matched. They stay NULL on purpose: converting them with a made-up rate would be wrong.
- **Don't sum local currency across countries.** Adding EUR + GBP + AUD gives a meaningless number. Local amounts are only compared within one currency; totals across countries use the USD column.

## Example output

| order_number | order_date | sales (USD) | country | currency | filled_rate | sales_in_local_currency |
|---|---|---|---|---|---|---|
| SO60447 | 2013-06-18 | 540 | France | EUR | 0.747720 | 403.77 |
| SO66091 | 2013-09-10 | 2295 | United Kingdom | GBP | 0.637310 | 1462.63 |
| SO68754 | 2013-10-20 | 5 | Canada | CAD | 1.029600 | 5.15 |
| SO51468 | 2013-01-15 | 120 | America | USD | NULL | 120.00 |

## Project structure

```
src/
  fetch_rates.py                  API → pandas → Bronze
sql/
  bronze_table.sql                Bronze table DDL
  silver_exchange_rates.sql       Silver table + calendar + forward fill
  gold_sales_local_currency.sql   Gold view: sales in local currency
  checks.sql                      Row counts and samples
dashboard.pbix                    Power BI report (in progress)
```

## Run it

> ⚠️ **This project builds on my data warehouse and doesn't work on its own.** The gold view reads `Gold.fact_sales` and `Gold.dim_customer`, which come from the [Sales-data-analysis](https://github.com/Jaikrishna02/Sales-data-analysis) repo. Set that up first.

**Requirements:** SQL Server, ODBC Driver 17 for SQL Server, Python 3

**Step 0: set up the warehouse**
```bash
git clone https://github.com/Jaikrishna02/Sales-data-analysis.git
```
Follow its README to create the `DataWarehouse` database and run the bronze, silver and gold scripts. At the end, `Gold.fact_sales` and `Gold.dim_customer` should exist.

**Then this project:**
```bash
git clone https://github.com/Jaikrishna02/<this-repo>.git
pip install -r requirements.txt
```

1. Run `sql/bronze_table.sql`.
2. Run `python src/fetch_rates.py`. 
   If your SQL Server instance isn't called `MSI`, change the server name in the connection string first.
3. Run `sql/silver_exchange_rates.sql`.
4. Run `sql/gold_sales_local_currency.sql`.
5. Check the results with `sql/checks.sql`.

## Tools

Python (requests, pandas, SQLAlchemy, pyodbc) · SQL Server (T-SQL: recursive CTE, correlated subquery, views) · Power BI · VS Code (mssql extension)

## Next steps

- Finish the Power BI page: exchange-rate trends and revenue per country in local currency
- Schedule the Python load to run daily (Windows Task Scheduler)
- Add a primary key on `(rate_date, currency)` in silver to enforce uniqueness
