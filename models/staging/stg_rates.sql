{{ config(materialized='view') }}

select
    cast(open_time as timestamp) as open_time,
    cast(close_time as timestamp) as close_time,
    cast(open as decimal(38,10)) as open_price,
    cast(high as decimal(38,10)) as high_price,
    cast(low as decimal(38,10)) as low_price,
    cast(close as decimal(38,10)) as close_price,
    cast(volume as decimal(38,10)) as volume,
    currency
from {{ source('src', 'rates') }}