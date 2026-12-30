import io
import random
from datetime import datetime, timedelta
import numpy as np
import pandas as pd
import requests
import yfinance as yf
from faker import Faker
from google.cloud import bigquery

PROJECT_ID = "reynold-wealthtech-bq"
LOCATION = "EU"
START_DATE = "2025-01-01"
END_DATE = "2026-12-30"

client = bigquery.Client(project=PROJECT_ID, location=LOCATION)
fake = Faker("de_DE")
Faker.seed(42)
np.random.seed(42)
random.seed(42)

# 1. Create GDPR-separated datasets in EU
for ds_name in ["raw_pii", "raw_wealthtech"]:
    ds = bigquery.Dataset(f"{PROJECT_ID}.{ds_name}")
    ds.location = LOCATION
    client.create_dataset(ds, exists_ok=True)
print("Datasets ready: raw_pii & raw_wealthtech (EU)")

# 2. Generate Synthetic Clients (PII isolated from Risk/Account metadata)
clients_pii = []
clients_meta = []
risk_tiers = ["Conservative", "Balanced", "Growth", "Aggressive"]

for i in range(1, 51):
    cid = f"CLI-{i:04d}"
    clients_pii.append({
        "client_id": cid,
        "full_name": fake.name(),
        "email": fake.email(),
        "iban": fake.iban(),
        "city": random.choice(["München", "Berlin", "Hamburg", "Frankfurt", "Stuttgart"]),
        "updated_at": pd.Timestamp("2025-01-01", tz="UTC")
    })
    clients_meta.append({
        "client_id": cid,
        "risk_profile": random.choice(risk_tiers),
        "onboarding_date": (datetime(2024, 6, 1) + timedelta(days=random.randint(0, 200))).date(),
        "management_fee_bps": random.choice([25, 45, 75]),
        "updated_at": pd.Timestamp("2025-01-01", tz="UTC")
    })

df_pii = pd.DataFrame(clients_pii)
df_meta = pd.DataFrame(clients_meta)

# 3. Pull Real Historical ETF Prices via yfinance (USD, EUR, CHF listed)
etfs = {
    "IWDA.AS": ("IE00B4L5Y983", "iShares Core MSCI World UCITS ETF", "Global Equity", "EUR"),
    "SPY":     ("US78462F1030", "SPDR S&P 500 ETF Trust", "US Equity", "USD"),
    "EXS1.DE": ("DE0005933931", "iShares Core DAX UCITS ETF", "German Equity", "EUR"),
    "CSSMI.SW":("CH0008899764", "iShares SMI ETF (CH)", "Swiss Equity", "CHF"),
    "EUNH.DE": ("IE00B4WXJJ64", "iShares Core Euro Govt Bond UCITS ETF", "Euro Bonds", "EUR"),
}

price_rows = []
for ticker, (isin, name, asset_class, ccy) in etfs.items():
    hist = yf.download(ticker, start=START_DATE, end=END_DATE, progress=False, auto_adjust=True)
    if isinstance(hist.columns, pd.MultiIndex):
        hist.columns = hist.columns.get_level_values(0)
    for dt, row in hist.iterrows():
        price_rows.append({
            "price_date": dt.date(),
            "ticker": ticker,
            "isin": isin,
            "security_name": name,
            "asset_class": asset_class,
            "trading_currency": ccy,
            "close_price": round(float(row["Close"]), 4)
        })

df_prices = pd.DataFrame(price_rows)
print(f"Downloaded {len(df_prices)} real market price rows.")

# 4. Pull Real Daily EUR FX Rates via yfinance (USD & CHF per 1 EUR)
ecb_rows = []
for ccy in ["USD", "CHF"]:
    fx_hist = yf.download(f"EUR{ccy}=X", start=START_DATE, end=END_DATE, progress=False, auto_adjust=True)
    if isinstance(fx_hist.columns, pd.MultiIndex):
        fx_hist.columns = fx_hist.columns.get_level_values(0)
    for dt, r in fx_hist.iterrows():
        ecb_rows.append({
            "rate_date": dt.date(),
            "quote_currency": ccy,
            "base_currency": "EUR",
            "fx_rate_per_eur": round(float(r["Close"]), 6)
        })

# Add EUR = 1.0 parity rows for clean joins
for dt in df_prices["price_date"].unique():
    ecb_rows.append({
        "rate_date": dt,
        "quote_currency": "EUR",
        "base_currency": "EUR",
        "fx_rate_per_eur": 1.0
    })

df_fx = pd.DataFrame(ecb_rows).drop_duplicates(subset=["rate_date", "quote_currency"])
print(f"Downloaded {len(df_fx)} official ECB FX rows.")

# 5. Generate Realistic Client Cash Flows & Trades
trading_days = sorted(df_prices["price_date"].unique())
price_lookup = df_prices.set_index(["price_date", "isin"])["close_price"].to_dict()
isin_ccy = {v[0]: v[3] for v in etfs.values()}
isins = list(isin_ccy.keys())

ledger_rows = []
tx_counter = 1

for cid in df_meta["client_id"]:
    # Initial EUR deposit on first trading day
    init_date = trading_days[0]
    init_cash = random.choice([10000.0, 25000.0, 50000.0, 100000.0])
    ledger_rows.append({
        "transaction_id": f"TX-{tx_counter:06d}",
        "client_id": cid,
        "trade_date": init_date,
        "transaction_type": "DEPOSIT",
        "isin": None,
        "quantity": 0.0,
        "execution_price_local": 0.0,
        "local_currency": "EUR",
        "fee_local": 0.0
    })
    tx_counter += 1

    # Buy initial ETF basket + periodic monthly savings plan (Sparplan!)
    for idx, dt in enumerate(trading_days):
        if idx == 0 or (dt.day <= 5 and idx % 20 == 0):
            if idx > 0:
                ledger_rows.append({
                    "transaction_id": f"TX-{tx_counter:06d}",
                    "client_id": cid,
                    "trade_date": dt,
                    "transaction_type": "DEPOSIT",
                    "isin": None,
                    "quantity": 0.0,
                    "execution_price_local": init_cash * 0.05,
                    "local_currency": "EUR",
                    "fee_local": 0.0
                })
                tx_counter += 1
            chosen_isin = random.choice(isins)
            px = price_lookup.get((dt, chosen_isin))
            if px:
                qty = round((init_cash * (0.4 if idx == 0 else 0.04)) / px, 4)
                ledger_rows.append({
                    "transaction_id": f"TX-{tx_counter:06d}",
                    "client_id": cid,
                    "trade_date": dt,
                    "transaction_type": "BUY",
                    "isin": chosen_isin,
                    "quantity": qty,
                    "execution_price_local": px,
                    "local_currency": isin_ccy[chosen_isin],
                    "fee_local": 1.99
                })
                tx_counter += 1

# Fix initial deposit cash amount storage in execution_price_local for consistency
df_ledger = pd.DataFrame(ledger_rows)
df_ledger.loc[(df_ledger["transaction_type"] == "DEPOSIT") & (df_ledger["execution_price_local"] == 0.0), "execution_price_local"] = 25000.0

# 6. Upload all tables to BigQuery
uploads = [
    (df_pii, "raw_pii.clients_pii"),
    (df_meta, "raw_wealthtech.clients_metadata"),
    (df_prices, "raw_wealthtech.market_prices_daily"),
    (df_fx, "raw_wealthtech.ecb_fx_rates_daily"),
    (df_ledger, "raw_wealthtech.transactions_ledger"),
]

job_config = bigquery.LoadJobConfig(write_disposition="WRITE_TRUNCATE")
for df, table_id in uploads:
    job = client.load_table_from_dataframe(df, f"{PROJECT_ID}.{table_id}", job_config=job_config, location=LOCATION)
    job.result()
    print(f"Loaded {len(df):,} rows -> {table_id}")

print("Ingestion complete!")
