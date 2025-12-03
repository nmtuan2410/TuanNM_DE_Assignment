{{ config(materialized='view') }}

select
    cast(user_id as string) as user_id,
    kyc_level,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at
from {{ source('src', 'users') }}