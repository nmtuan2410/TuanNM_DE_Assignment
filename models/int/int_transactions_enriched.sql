{{ config(
    materialized='incremental',
    unique_key='tx_id'
) }}

with joined_data as (
    select
        t.*,
        r.close_price as usd_rate,
        t.destination_amount * r.close_price as value_usd
    from {{ ref('stg_transactions') }} t
    left join {{ ref('stg_rates') }} r
        on t.destination_currency = r.currency
        and t.created_at between r.open_time and r.close_time
)

select *
from joined_data

{% if is_incremental() %}
where tx_id not in (select tx_id from {{ this }})
{% endif %}
