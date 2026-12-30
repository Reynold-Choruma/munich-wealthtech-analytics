# Munich WealthTech & CFA Portfolio Analytics Engine (BigQuery + dbt Core)

An end-to-end, GDPR-aware **Analytics Engineering** pipeline modeled after a European digital wealth manager. Built on **Google BigQuery (EU)** and **dbt Core**, this project transforms raw multi-currency client ledgers, real ETF market data (`yfinance`), and daily `EUR` FX rates (also from Yahoo Finance, not official ECB reference rates) into **CFA Level I–aligned portfolio performance and risk marts**.

All clients and transactions are synthetic. This is a portfolio project, not a certified or audited system.

---

## System Architecture

```text
[yfinance ETFs + EUR FX]  ──┐
[Synthetic German Ledger] ──┼──► BigQuery (EU: raw_wealthtech & raw_pii)
                            │
                            ▼
              ┌───────────────────────────┐
              │       dbt Core (SQL)      │
              ├───────────────────────────┤
              │ 1. Staging (stg_)         │ ──► SHA-256 pseudonymisation, deduplication
              │ 2. Snapshots (SCD Type 2) │ ──► MiFID II risk-tier audit history
              │ 3. Intermediate (int_)    │ ──► Calendar spine, weekend forward-fill, TWR
              │ 4. Marts (dim_ & fct_)    │ ──► Partitioned NAV fact & Sharpe/Drawdown mart
              └───────────────────────────┘
                            │
                            ▼
              [GitHub Actions CI/CD] + [Looker Studio BI (Planned)]
```

---

## Key Analytics Engineering & CFA Highlights

1. **Continuous Calendar Spine & Market Holiday Forward-Fill (`int_daily_prices_filled`):**
   * Uses BigQuery `GENERATE_DATE_ARRAY` and `LAST_VALUE(... IGNORE NULLS)` window functions to carry Friday closing ETF prices and FX rates across weekends and exchange holidays.
2. **CFA-Aligned Time-Weighted Return (`int_twr_subperiods` & `mart_cfa_performance_metrics`):**
   * Eliminates distortion from external client deposits and monthly *Sparpläne* by geometrically linking daily sub-period returns: $R_t = \frac{V_{\text{end}} - (V_{\text{start}} + CF_t)}{V_{\text{start}} + CF_t}$ (external flows are treated as arriving at the start of the day).
   * Computes rolling **30-day annualized volatility** ($\sigma \times \sqrt{252}$), **Maximum Drawdown**, and **Sharpe Ratio** benchmarked against the ECB €STR risk-free rate.
3. **Privacy by Design & Right to be Forgotten (`macros/gdpr_forget_client.sql`):**
   * Isolates raw names and IBANs in a restricted `raw_pii` BigQuery dataset (`EU` region) and exposes SHA-256 `client_key` hashes in analytics marts. These are pseudonymous, not anonymous, so they remain personal data. Includes a runnable dbt macro (`dbt run-operation gdpr_forget_client`) to purge individual client PII upon request.
4. **MiFID II Slowly Changing Dimensions (`snapshots/snap_client_risk_profile.sql`):**
   * Tracks historical changes to client risk profiles (`Conservative` → `Growth`) to support point-in-time suitability audits.
5. **Warehouse Cost Optimization & Financial Reconciliation (`tests/assert_nav_reconciliation.sql`):**
   * Configures `fct_daily_portfolio_valuation` as an **incremental model** partitioned by `valuation_date` and clustered by `client_key` (mirroring Databricks Delta Lake partitioning/Z-Ordering), guarded by a singular test asserting zero cent-level divergence between cash + holdings and total NAV.

---

## Data Model (Star Schema)

* **`dim_clients`:** Pseudonymised synthetic client attributes (`city`, `risk_profile`, `management_fee_bps`).
* **`fct_daily_portfolio_valuation`:** Incremental daily grain (`client_key` × `valuation_date`) tracking `cash_balance_eur`, `holdings_market_value_eur`, `total_nav_eur`, `external_cash_flow_eur`, and `daily_twr_return`.
* **`mart_cfa_performance_metrics`:** Executive risk & return summary reporting `cumulative_twr_pct`, `annualized_volatility_pct`, `max_drawdown_pct`, and `sharpe_ratio_proxy`.

---

## How to Run Locally

```bash
# 1. Authenticate with Google Cloud & install dependencies
gcloud auth application-default login
pip install -r requirements.txt

# 2. Ingest real ETF prices, FX rates, and synthetic ledger into BigQuery (EU)
python ingestion/load_to_bigquery.py

# 3. Build all dbt models, snapshots, and financial reconciliation tests
cd wealthtech_analytics
dbt build --full-refresh
dbt docs generate && dbt docs serve
```

---

## Data Notes & Known Limitations

* **Savings plan:** one deposit and one ETF purchase on the first trading day of each month, chosen among exchanges open that day.
* **Currency:** USD and CHF purchases are converted from the euro budget at that day's rate.
* **Adjusted prices:** `auto_adjust=True` restates past prices after dividends, so reloading can change historical results.
* **Reloads:** ingestion overwrites the raw tables, including `raw_pii`, so a previously erased synthetic client is recreated.
* **Risk metrics:** forward-filled weekends and holidays should be excluded before annualising with √252.
* **Pseudonymisation:** client IDs are sequential, so unsalted hashes are easy to reverse. A keyed hash is planned.
* **Risk-profile history:** the generated profiles do not change yet, so the SCD2 snapshot holds no history.
* **Licensing:** Yahoo Finance data is used for personal and educational purposes and is not redistributed.
