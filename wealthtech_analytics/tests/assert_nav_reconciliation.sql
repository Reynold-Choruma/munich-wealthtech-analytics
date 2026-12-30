-- Fails if cash + holdings diverges from total_nav_eur by more than 0.01 EUR
select
    client_key,
    valuation_date,
    cash_balance_eur,
    holdings_market_value_eur,
    total_nav_eur
from {{ ref('fct_daily_portfolio_valuation') }}
where abs((cash_balance_eur + holdings_market_value_eur) - total_nav_eur) > 0.01
