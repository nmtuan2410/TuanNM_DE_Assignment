{{ config(
    materialized='incremental',
    unique_key='tx_id'
) }}

with filtered_data as (
    select
        tx_id,
        user_id,
        created_at,
        value_usd,
        kyc_at_transaction
    from {{ ref('int_transactions_with_kyc') }}
    where status = 'COMPLETED'
)

select *
from filtered_data

{% if is_incremental() %}
where tx_id not in (select tx_id from {{ this }})
{% endif %}
