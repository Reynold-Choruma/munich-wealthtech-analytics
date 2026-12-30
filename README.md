# Munich WealthTech & CFA Portfolio Analytics Engine (BigQuery + dbt Core)

An end-to-end, GDPR-compliant **Analytics Engineering** pipeline modeled after a European digital wealth manager. Built on **Google BigQuery (EU)** and **dbt Core**, this project transforms raw multi-currency client ledgers, real ETF market data (`yfinance`), and daily `EUR` FX rates into **CFA Level I–aligned portfolio performance and risk marts**.

---

## Business Problem & Architecture
European wealth managers must reconcile multi-currency client portfolios daily, calculate cash-flow-neutral returns, enforce **MiFID II** historical risk-profile auditability, and isolate client PII under **GDPR**.

```text
[yfinance ETFs + EUR FX]  ──┐
[Synthetic German Ledger] ──┼──► BigQuery (EU: raw_wealthtech & raw_pii)
                            │
                            ▼
              ┌───────────────────────────┐
              │       dbt Core (SQL)      │
              ├───────────────────────────┤
              │ 1. Staging (stg_)         │ ──► SHA-256 PII hashing, deduplication
              │ 2. Snapshots (SCD Type 2) │ ──► MiFID II risk-tier audit history
              │ 3. Intermediate (int_)    │ ──► 365-day spine, weekend forward-fill, TWR
              │ 4. Marts (dim_ & fct_)    │ ──► Partitioned NAV fact & Sharpe/Drawdown mart
              └───────────────────────────┘
```

---

## Key Analytics Engineering & CFA Highlights

1. **Continuous Calendar Spine & Market Holiday Forward-Fill (`int_daily_prices_filled`):**
   * Uses BigQuery `GENERATE_DATE_ARRAY` and `LAST_VALUE(... IGNORE NULLS)` window functions to carry Friday closing ETF prices and FX rates across weekends and market holidays.
2. **CFA-Compliant Time-Weighted Return (`int_twr_subperiods` & `mart_cfa_performance_metrics`):**
   * Eliminates distortion from external client deposits/withdrawals (*Sparpläne*) by geometrically linking daily sub-period returns: $R_t = \frac{V_{\text{end}} - (V_{\text{start}} + CF_t)}{V_{\text{start}} + CF_t}$.
   * Computes rolling **30-day annualized volatility** ($\sigma \times \sqrt{252}$), **Maximum Drawdown**, and **Sharpe Ratio** benchmarked against the ECB €STR risk-free rate.
3. **GDPR-by-Design & Right to be Forgotten (`macros/gdpr_forget_client.sql`):**
   * Isolates raw names and IBANs in a restricted `raw_pii` BigQuery dataset (`EU` region) and exposes only salted SHA-256 `client_key` hashes in analytics marts. Includes a runnable dbt macro to purge individual client PII upon request.
4. **MiFID II Slowly Changing Dimensions (`snapshots/snap_client_risk_profile.sql`):**
   * Tracks historical changes to client risk profiles (`Conservative` → `Growth`) to support point-in-time suitability audits.
5. **Warehouse Cost Optimization & Financial Reconciliation (`tests/assert_nav_reconciliation.sql`):**
   * Configures `fct_daily_portfolio_valuation` as an **incremental model** partitioned by `valuation_date` and clustered by `client_key` (mirroring Databricks Delta Lake partitioning/Z-Ordering), guarded by a singular test asserting zero cent-level divergence between cash + holdings and total NAV.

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
dbt build
dbt docs generate && dbt docs serve
```
