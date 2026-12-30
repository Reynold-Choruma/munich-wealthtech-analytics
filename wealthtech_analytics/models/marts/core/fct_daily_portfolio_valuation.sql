{{
    config(
        materialized='incremental',
        unique_key=['client_key', 'valuation_date'],
        partition_by={
            "field": "valuation_date",
            "data_type": "date",
            "granularity": "day"
        },
        cluster_by=["client_key"]
    )
}}

select
    client_key,
    valuation_date,
    cash_balance_eur,
    holdings_market_value_eur,
    total_nav_eur,
    external_cash_flow_eur,
    fees_eur,
    round(daily_twr_return, 6) as daily_twr_return
from {{ ref('int_twr_subperiods') }}

{% if is_incremental() %}
  -- Lookback window of 3 days to capture late-arriving settlements
  where valuation_date >= date_sub((select max(valuation_date) from {{ this }}), interval 3 day)
{% endif %}
