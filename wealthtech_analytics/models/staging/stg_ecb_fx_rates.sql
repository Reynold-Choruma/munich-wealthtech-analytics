select
    cast(rate_date as date) as rate_date,
    upper(trim(quote_currency)) as quote_currency,
    upper(trim(base_currency)) as base_currency,
    cast(fx_rate_per_eur as numeric) as fx_rate_per_eur
from {{ source('raw_wealthtech', 'ecb_fx_rates_daily') }}
where fx_rate_per_eur > 0
