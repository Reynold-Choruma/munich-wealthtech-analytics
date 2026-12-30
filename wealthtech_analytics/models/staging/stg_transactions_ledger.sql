select
    trim(transaction_id) as transaction_id,
    to_hex(sha256(cast(client_id as string))) as client_key,
    trim(client_id) as client_id,
    cast(trade_date as date) as trade_date,
    upper(trim(transaction_type)) as transaction_type,
    trim(isin) as isin,
    cast(quantity as numeric) as quantity,
    cast(execution_price_local as numeric) as execution_price_local,
    upper(trim(local_currency)) as local_currency,
    cast(fee_local as numeric) as fee_local
from {{ source('raw_wealthtech', 'transactions_ledger') }}
