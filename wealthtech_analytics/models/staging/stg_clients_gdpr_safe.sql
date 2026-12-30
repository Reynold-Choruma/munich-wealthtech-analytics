select
    to_hex(sha256(cast(m.client_id as string))) as client_key,
    m.client_id,
    p.city,
    m.risk_profile,
    cast(m.onboarding_date as date) as onboarding_date,
    cast(m.management_fee_bps as int64) as management_fee_bps,
    cast(m.updated_at as timestamp) as updated_at
from {{ source('raw_wealthtech', 'clients_metadata') }} as m
left join {{ source('raw_pii', 'clients_pii') }} as p
    on m.client_id = p.client_id
