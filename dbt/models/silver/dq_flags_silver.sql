-- Silver: one row per data-quality issue, for the reviewer to check before
-- the bulletin is signed off. Severity:
--   high   = blocks figures in the bulletin (row excluded from reporting)
--   medium = figures still reported, but grouping or mapping may be wrong
--   low    = informational, for the data owner

{{ config(materialized='table') }}

with clinical as (
    select * from {{ ref('clinical_neonatal_silver') }}
),

facilities as (
    select * from {{ ref('facilities_silver') }}
),

-- every month between the first and last month in the extract, per facility
expected_periods as (
    select
        f.facility_id,
        to_char(m.month_start, 'YYYY-MM') as reporting_month
    from facilities f
    cross join generate_series(
        (select min(month_start) from clinical),
        (select max(month_start) from clinical),
        interval '1 month'
    ) as m(month_start)
),

conflicting_duplicates as (
    select distinct
        'conflicting_duplicate_period'      as check_name,
        'high'                              as severity,
        facility_id,
        reporting_month                     as period,
        records_in_period || ' records with different values for the same month; '
            || 'all copies excluded until the data owner confirms which is correct'
                                            as detail
    from clinical
    where is_conflicting_duplicate
),

missing_periods as (
    select
        'missing_period'                    as check_name,
        'high'                              as severity,
        e.facility_id,
        e.reporting_month                   as period,
        'No record for this month'          as detail
    from expected_periods e
    left join (select distinct facility_id, reporting_month from clinical) c
        on c.facility_id = e.facility_id
       and c.reporting_month = e.reporting_month
    where c.facility_id is null
),

births_mismatch as (
    select
        'births_mismatch' as check_name, 
        'high' as severity, 
        facility_id, 
        reporting_month as period,
        'live_births + stillbirths <> total_deliveries' as detail
    from clinical
    where is_births_mismatch
),

death_cause_mismatch as (
    select
        'death_cause_mismatch' as check_name, 
        'medium' as severity, 
        facility_id, 
        reporting_month as period,
        'causes of death do not add up to total neonatal deaths' as detail
    from clinical
    where is_death_cause_mismatch
),

type_tier_mismatch as (
    select
        'facility_type_tier_mismatch' as check_name, 
        'medium' as severity, 
        facility_id, 
        null::text as period,
        'Name says ' || facility_type_from_name || ' but tier and capacity indicate '
            || tier_level || '; facility name likely mislabelled, confirm against the master facility list' as detail
    from facilities
    where is_type_tier_mismatch
),

gps_outside as (
    select
        'gps_outside_rwanda' as check_name, 
        'low' as severity, 
        facility_id, 
        null::text as period,
        'Coordinates (' || gps_lat || ', ' || gps_lon || ') fall outside Rwanda' as detail
    from facilities
    where is_gps_outside_rwanda
),

nicu_inconsistent as (
    select
        'nicu_inconsistent' as check_name, 
        'low' as severity, 
        facility_id, 
        null::text as period,
        'NICU reported as available with 0 beds' as detail
    from facilities
    where is_nicu_inconsistent
),

incubator_count_invalid as (
    select
        'incubator_count_invalid' as check_name, 
        'low' as severity, 
        facility_id, 
        null::text as period,
        'Functional incubators exceed total incubators' as detail
    from facilities
    where is_incubator_count_invalid
)


select * from conflicting_duplicates
union all select * from missing_periods
union all select * from births_mismatch
union all select * from death_cause_mismatch
union all select * from type_tier_mismatch
union all select * from gps_outside
union all select * from nicu_inconsistent
union all select * from incubator_count_invalid