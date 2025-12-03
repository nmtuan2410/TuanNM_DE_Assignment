{{ config(materialized='table') }}

select
    user_id,
    kyc_level,
    effective_from,
    effective_to
from {{ ref('int_users_kyc_history') }}
