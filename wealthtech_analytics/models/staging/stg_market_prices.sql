select
    cast(price_date as date) as price_date,
    trim(ticker) as ticker,
    trim(isin) as isin,
    trim(security_name) as security_name,
    trim(asset_class) as asset_class,
    upper(trim(trading_currency)) as trading_currency,
    cast(close_price as numeric) as close_price
from {{ source('raw_wealthtech', 'market_prices_daily') }}
where close_price is not null
