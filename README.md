# Munich WealthTech & CFA Portfolio Analytics Engine (BigQuery + dbt Core)

An end-to-end, GDPR-compliant **Analytics Engineering** pipeline modeled after a European digital wealth manager. Built on **Google BigQuery (EU)** and **dbt Core**, this project transforms raw multi-currency client ledgers, real ETF market data (`yfinance`), and daily `EUR` FX rates into **CFA Level I–aligned portfolio performance and risk marts**.

## Key Analytics Engineering & CFA Highlights
1. **Continuous Calendar Spine & Market Holiday Forward-Fill (`int_daily_prices_filled`):** Uses BigQuery `GENERATE_DATE_ARRAY` and `LAST_VALUE(... IGNORE NULLS)` to carry Friday closing prices and FX rates across weekends/holidays.
2. **CFA-Compliant Time-Weighted Return (`int_twr_subperiods` & `mart_cfa_performance_metrics`):** Eliminates external cash-flow distortion (*Sparpläne*) and computes rolling 30-day annualized volatility, Max Drawdown, and Sharpe Ratio.
3. **GDPR-by-Design (`macros/gdpr_forget_client.sql`):** Isolates raw PII in a restricted `raw_pii` BigQuery dataset (`EU`) and exposes only SHA-256 `client_key` hashes in analytics marts.
4. **MiFID II SCD Type 2 (`snapshots/snap_client_risk_profile.sql`):** Tracks historical client risk-profile changes for point-in-time suitability audits.
5. **BigQuery Optimization & Reconciliation (`tests/assert_nav_reconciliation.sql`):** Incremental fact table partitioned by `valuation_date` and clustered by `client_key`, guarded by a cent-level NAV reconciliation test.
