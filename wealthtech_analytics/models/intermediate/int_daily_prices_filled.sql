with date_bounds as (
    select
        min(price_date) as min_date,
        max(price_date) as max_date
    from {{ ref('stg_market_prices') }}
),

calendar_spine as (
    select calendar_date
    from date_bounds,
    unnest(generate_date_array(min_date, max_date, interval 1 day)) as calendar_date
),

securities as (
    select distinct
        isin,
        ticker,
        security_name,
        asset_class,
        trading_currency
    from {{ ref('stg_market_prices') }}
),

spine_x_securities as (
    select
        c.calendar_date,
        s.isin,
        s.ticker,
        s.security_name,
        s.asset_class,
        s.trading_currency
    from calendar_spine as c
    cross join securities as s
),

joined_raw as (
    select
        sp.calendar_date,
        sp.isin,
        sp.ticker,
        sp.security_name,
        sp.asset_class,
        sp.trading_currency,
        p.close_price as raw_close_price,
        fx.fx_rate_per_eur as raw_fx_rate
    from spine_x_securities as sp
    left join {{ ref('stg_market_prices') }} as p
        on sp.calendar_date = p.price_date
        and sp.isin = p.isin
    left join {{ ref('stg_ecb_fx_rates') }} as fx
        on sp.calendar_date = fx.rate_date
        and sp.trading_currency = fx.quote_currency
)

select
    calendar_date,
    isin,
    ticker,
    security_name,
    asset_class,
    trading_currency,
    last_value(raw_close_price ignore nulls) over (
        partition by isin
        order by calendar_date
        rows between unbounded preceding and current row
    ) as close_price_local,
    coalesce(
        last_value(raw_fx_rate ignore nulls) over (
            partition by trading_currency
            order by calendar_date
            rows between unbounded preceding and current row
        ),
        1.0
    ) as fx_rate_per_eur,
    (raw_close_price is null) as is_market_closed_day
from joined_raw
