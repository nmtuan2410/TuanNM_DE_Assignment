{{ config(materialized='view') }}

select
    cast(tx_id as string) as tx_id,
    cast(user_id as string) as user_id,
    upper(source_currency) as source_currency,
    upper(destination_currency) as destination_currency,
    cast(source_amount as decimal(38,10)) as source_amount,
    cast(destination_amount as decimal(38,10)) as destination_amount,
    cast(created_at as timestamp) as created_at,
    status
from {{ source('src', 'transactions') }}
where status in ('success', 'completed')