select
    client_key,
    city,
    risk_profile,
    onboarding_date,
    management_fee_bps,
    updated_at
from {{ ref('stg_clients_gdpr_safe') }}
