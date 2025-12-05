import pandas as pd
from sqlalchemy import create_engine

# Create connection
engine = create_engine(
    "postgresql://metabase:mysecretpassword@localhost:5430/metabaseappdb"
)

df = pd.read_csv(
    "trades.csv", parse_dates=["Transfer Date"], date_format="%m/%d/%Y %H:%M"
)
columns = [
    col.lower().strip().replace(" ", "_").replace("-", "_").replace("/", "_")
    for col in df.columns
]

df.columns = columns

## Data Cleaning
df["settled_pl"] = pd.to_numeric(
    df["settled_pl"]
    .replace({"—": None})
    .apply(lambda x: x.replace(",", "") if isinstance(x, str) else x),
    errors="coerce",
)

df["trade_amount"] = pd.to_numeric(
    df["trade_amount"].apply(lambda x: x.replace(",", "") if isinstance(x, str) else x),
    errors="coerce",
)

df["transfer_date"] = pd.to_datetime(df["transfer_date"], format="mixed")
print(df.info())

df.to_sql("trades", engine, if_exists="replace", index=False)


def main():
    # print(df)
    pass


if __name__ == "__main__":
    main()
