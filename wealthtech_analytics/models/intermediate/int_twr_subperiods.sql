with lagged_nav as (
    select
        client_key,
        client_id,
        valuation_date,
        cash_balance_eur,
        holdings_market_value_eur,
        total_nav_eur,
        external_cash_flow_eur,
        fees_eur,
        lag(total_nav_eur) over (
            partition by client_key
            order by valuation_date
        ) as prev_day_nav_eur
    from {{ ref('int_daily_positions_spine') }}
)

select
    *,
    -- CFA Level I Time-Weighted Return (assuming cash flows occur at start of day)
    case
        when prev_day_nav_eur is null then 0.0
        when (prev_day_nav_eur + external_cash_flow_eur) <= 0 then 0.0
        else (total_nav_eur - (prev_day_nav_eur + external_cash_flow_eur))
             / (prev_day_nav_eur + external_cash_flow_eur)
    end as daily_twr_return
from lagged_nav
