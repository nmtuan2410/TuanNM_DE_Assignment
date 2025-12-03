{{ config(materialized='table') }}

select distinct
    currency
from {{ ref('stg_rates') }}