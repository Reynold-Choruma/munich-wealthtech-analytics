{% macro gdpr_forget_client(target_client_id) %}
  {% set delete_sql %}
    delete from `reynold-wealthtech-bq.raw_pii.clients_pii`
    where client_id = '{{ target_client_id }}';
  {% endset %}
  {% do run_query(delete_sql) %}
  {{ log("GDPR Right-to-be-Forgotten executed for client_id: " ~ target_client_id, info=True) }}
{% endmacro %}
