{{ config(
    materialized='incremental',
    unique_key='tx_id'
) }}

with joined_data as (
    select
        t.*,
        k.kyc_level as kyc_at_transaction
    from {{ ref('int_transactions_enriched') }} t
    left join {{ ref('int_users_kyc_history') }} k
        on t.user_id = k.user_id
        and t.created_at >= k.effective_from
        and t.created_at < k.effective_to
)

select *
from joined_data

{% if is_incremental() %}
where tx_id not in (select tx_id from {{ this }})
{% endif %}
