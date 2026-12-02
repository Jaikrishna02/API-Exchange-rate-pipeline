from numpy import append
import requests
import json
import pandas as pd
import datetime
import sqlalchemy as sa

start_date = "2010-12-29"
end_date = datetime.date.today().isoformat()
currencies = ["EUR", "GBP", "CAD", "AUD"]

url = f"https://api.frankfurter.dev/v1/{start_date}..{end_date}?base=USD&symbols={','.join(currencies)}"

response = requests.get(url)

response.raise_for_status() 

data = response.json()

table = pd.DataFrame(data['rates']).T
table.reset_index(inplace=True)

rearranged_table = pd.melt(table, id_vars=["index"] )
rearranged_table.columns = ["rate_date", "currency", "rate"]
rearranged_table['rate_date'] = pd.to_datetime(rearranged_table['rate_date'])

print(rearranged_table.head())
print(rearranged_table.tail())
print(rearranged_table.shape)

engine = sa.create_engine("mssql+pyodbc://@MSI/DataWarehouse?driver=ODBC+Driver+17+for+SQL+Server&trusted_connection=yes")
with engine.begin() as conn:
    conn.execute(sa.text("TRUNCATE TABLE Bronze.api_exchange_rates "))
    rearranged_table.to_sql("api_exchange_rates", schema = "Bronze", con = conn, index = False, if_exists = "append")
