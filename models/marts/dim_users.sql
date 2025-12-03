{{ config(materialized='table') }}

select
    user_id,
    created_at,
    updated_at
from {{ ref('stg_users') }}