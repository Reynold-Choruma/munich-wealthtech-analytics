{% snapshot snap_client_risk_profile %}

{{
    config(
      target_schema='snapshots',
      unique_key='client_key',
      strategy='timestamp',
      updated_at='updated_at',
    )
}}

select
    client_key,
    client_id,
    city,
    risk_profile,
    management_fee_bps,
    updated_at
from {{ ref('stg_clients_gdpr_safe') }}

{% endsnapshot %}
