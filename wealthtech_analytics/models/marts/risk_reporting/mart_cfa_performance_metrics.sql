with daily_stats as (
    select
        f.client_key,
        c.city,
        c.risk_profile,
        f.valuation_date,
        f.total_nav_eur,
        f.daily_twr_return,
        -- Compound daily sub-period returns using exp(sum(ln(1 + r)))
        exp(sum(ln(1 + f.daily_twr_return)) over (
            partition by f.client_key
            order by f.valuation_date
            rows between unbounded preceding and current row
        )) - 1 as cumulative_twr_return,
        -- Rolling 30-day annualized volatility (sqrt(252) scaling)
        stddev_samp(f.daily_twr_return) over (
            partition by f.client_key
            order by f.valuation_date
            rows between 29 preceding and current row
        ) * sqrt(252) as rolling_30d_annualized_vol,
        -- Running peak NAV for Max Drawdown
        max(f.total_nav_eur) over (
            partition by f.client_key
            order by f.valuation_date
            rows between unbounded preceding and current row
        ) as running_peak_nav_eur
    from {{ ref('fct_daily_portfolio_valuation') }} as f
    left join {{ ref('dim_clients') }} as c
        on f.client_key = c.client_key
),

latest_day as (
    select *
    from daily_stats
    qualify row_number() over (partition by client_key order by valuation_date desc) = 1
),

max_dd as (
    select
        client_key,
        min((total_nav_eur - running_peak_nav_eur) / nullif(running_peak_nav_eur, 0)) as max_drawdown
    from daily_stats
    group by 1
)

select
    l.client_key,
    l.city,
    l.risk_profile,
    l.valuation_date as as_of_date,
    round(l.total_nav_eur, 2) as current_nav_eur,
    round(l.cumulative_twr_return * 100, 2) as cumulative_twr_pct,
    round(coalesce(l.rolling_30d_annualized_vol, 0) * 100, 2) as annualized_volatility_pct,
    round(coalesce(m.max_drawdown, 0) * 100, 2) as max_drawdown_pct,
    -- Excess return over 2.50% ECB risk-free benchmark divided by volatility
    round(
        safe_divide((l.cumulative_twr_return - 0.025), nullif(l.rolling_30d_annualized_vol, 0)),
        2
    ) as sharpe_ratio_proxy
from latest_day as l
left join max_dd as m
    on l.client_key = m.client_key
