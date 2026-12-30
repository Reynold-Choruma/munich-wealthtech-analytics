with client_start as (
    select
        client_key,
        client_id,
        min(trade_date) as first_activity_date
    from {{ ref('stg_transactions_ledger') }}
    group by 1, 2
),

calendar as (
    select distinct calendar_date
    from {{ ref('int_daily_prices_filled') }}
),

client_calendar as (
    select
        cs.client_key,
        cs.client_id,
        cal.calendar_date
    from client_start as cs
    inner join calendar as cal
        on cal.calendar_date >= cs.first_activity_date
),

-- Convert every transaction into EUR cash impact and share delta
tx_eur as (
    select
        t.client_key,
        t.trade_date,
        t.transaction_type,
        t.isin,
        t.quantity,
        t.fee_local / coalesce(fx.fx_rate_per_eur, 1.0) as fee_eur,
        case
            when t.transaction_type = 'DEPOSIT' then t.execution_price_local
            when t.transaction_type = 'WITHDRAWAL' then -1 * t.execution_price_local
            else 0
        end as external_cash_flow_eur,
        case
            when t.transaction_type = 'DEPOSIT' then t.execution_price_local
            when t.transaction_type = 'WITHDRAWAL' then -1 * t.execution_price_local
            when t.transaction_type = 'BUY' then -1 * ((t.quantity * t.execution_price_local + t.fee_local) / coalesce(fx.fx_rate_per_eur, 1.0))
            when t.transaction_type = 'SELL' then ((t.quantity * t.execution_price_local - t.fee_local) / coalesce(fx.fx_rate_per_eur, 1.0))
            else 0
        end as net_cash_delta_eur
    from {{ ref('stg_transactions_ledger') }} as t
    left join {{ ref('int_daily_prices_filled') }} as fx
        on t.trade_date = fx.calendar_date
        and t.local_currency = fx.trading_currency
        and (t.isin = fx.isin or t.isin is null)
),

daily_cash_agg as (
    select
        client_key,
        trade_date,
        sum(external_cash_flow_eur) as daily_external_cash_flow_eur,
        sum(net_cash_delta_eur) as daily_net_cash_delta_eur,
        sum(fee_eur) as daily_fees_eur
    from tx_eur
    group by 1, 2
),

-- Daily cumulative cash per client
client_daily_cash as (
    select
        cc.client_key,
        cc.client_id,
        cc.calendar_date,
        coalesce(dc.daily_external_cash_flow_eur, 0) as external_cash_flow_eur,
        coalesce(dc.daily_fees_eur, 0) as fees_eur,
        sum(coalesce(dc.daily_net_cash_delta_eur, 0)) over (
            partition by cc.client_key
            order by cc.calendar_date
            rows between unbounded preceding and current row
        ) as cash_balance_eur
    from client_calendar as cc
    left join daily_cash_agg as dc
        on cc.client_key = dc.client_key
        and cc.calendar_date = dc.trade_date
),

-- Daily share movements per client and ISIN
daily_share_deltas as (
    select
        client_key,
        trade_date,
        isin,
        sum(case
            when transaction_type = 'BUY' then quantity
            when transaction_type = 'SELL' then -1 * quantity
            else 0
        end) as share_delta
    from tx_eur
    where isin is not null
    group by 1, 2, 3
),

client_securities as (
    select distinct client_key, isin
    from daily_share_deltas
),

holdings_grid as (
    select
        cc.client_key,
        cc.calendar_date,
        cs.isin,
        sum(coalesce(dsd.share_delta, 0)) over (
            partition by cc.client_key, cs.isin
            order by cc.calendar_date
            rows between unbounded preceding and current row
        ) as cumulative_shares
    from client_calendar as cc
    inner join client_securities as cs
        on cc.client_key = cs.client_key
    left join daily_share_deltas as dsd
        on cc.client_key = dsd.client_key
        and cc.calendar_date = dsd.trade_date
        and cs.isin = dsd.isin
),

daily_holdings_valued as (
    select
        hg.client_key,
        hg.calendar_date,
        sum((hg.cumulative_shares * pf.close_price_local) / pf.fx_rate_per_eur) as holdings_market_value_eur
    from holdings_grid as hg
    inner join {{ ref('int_daily_prices_filled') }} as pf
        on hg.calendar_date = pf.calendar_date
        and hg.isin = pf.isin
    group by 1, 2
)

select
    cdc.client_key,
    cdc.client_id,
    cdc.calendar_date as valuation_date,
    round(cdc.cash_balance_eur, 4) as cash_balance_eur,
    round(coalesce(dhv.holdings_market_value_eur, 0), 4) as holdings_market_value_eur,
    round(cdc.cash_balance_eur + coalesce(dhv.holdings_market_value_eur, 0), 4) as total_nav_eur,
    round(cdc.external_cash_flow_eur, 4) as external_cash_flow_eur,
    round(cdc.fees_eur, 4) as fees_eur
from client_daily_cash as cdc
left join daily_holdings_valued as dhv
    on cdc.client_key = dhv.client_key
    and cdc.calendar_date = dhv.calendar_date
