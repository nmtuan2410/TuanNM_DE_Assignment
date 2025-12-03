{{ config(materialized='table') }}

-- 1. Extract new data from the source
with source_data as (
    select
        user_id,
        kyc_level,
        created_at,
        updated_at
    from {{ ref('stg_users') }}
),

-- 2. Identify records that are new or changed compared to the current target records
new_records as (
    select
        s.*
    from source_data s
    left join {{ this }} t
        on s.user_id = t.user_id
       and t.is_current = 1
    where t.user_id is null
       or t.kyc_level <> s.kyc_level
),

-- 3. Close current records that are being updated
closed_rows as (
    select
        t.user_id,
        t.kyc_level,
        t.effective_from,
        n.updated_at as effective_to,
        0 as is_current
    from {{ this }} t
    join new_records n
        on t.user_id = n.user_id
    where t.is_current = 1
),

-- 4. Prepare new records to insert
new_insert_rows as (
    select
        user_id,
        kyc_level,
        updated_at as effective_from,
        null as effective_to,
        1 as is_current
    from new_records
),

-- 5. Keep unchanged records
unchanged_rows as (
    select
        t.user_id,
        t.kyc_level,
        t.effective_from,
        t.effective_to,
        t.is_current
    from {{ this }} t
    where ( t.user_id not in (select user_id from new_records) or t.is_current !=1)
)

-- 6. Combine all results
select * from closed_rows
union all
select * from new_insert_rows
union all
select * from unchanged_rows
