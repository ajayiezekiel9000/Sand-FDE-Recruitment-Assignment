-- Silver: monthly clinical data, typed and checked.
--
-- Duplicate periods: 2024-01 and 2024-03 arrive twice for every facility with
-- different values. Both copies look like complete months, and the extract has
-- no timestamp or version to choose between them. Rather than guess, both
-- copies are kept, flagged as conflicting, and excluded from reporting
-- (is_reportable = false) until the data owner confirms which is correct.

with src as (
    select 
        trim(facility_id)                                   as facility_id,
        trim(reporting_month)                               as reporting_month,
        total_deliveries,
        live_births,
        stillbirths,
        neonatal_deaths_0_7d,
        neonatal_deaths_8_28d,
        death_birth_asphyxia,
        death_prematurity,
        death_sepsis,
        death_congenital,
        death_other,
        avg_gestational_age,
        preterm_births_28_32w,
        preterm_births_32_37w,
        apgar_less_7_at_5min,
        birth_weight_less_2500g,
        _loaded_at
    from {{ ref('clinical_neonatal_bronze') }}
),

counted as (
    select
        *,
        count(*) over (partition by facility_id, reporting_month) as records_in_period
    from src
),

typed as (
    select
        facility_id,
        reporting_month,
        to_date(reporting_month || '-01', 'YYYY-MM-DD')     as month_start,

        total_deliveries,
        live_births,
        stillbirths,
        neonatal_deaths_0_7d,
        neonatal_deaths_8_28d,
        coalesce(neonatal_deaths_0_7d, 0) + coalesce(neonatal_deaths_8_28d, 0)        as neonatal_deaths_total,

        death_birth_asphyxia,
        death_prematurity,
        death_sepsis,
        death_congenital,
        death_other,

        avg_gestational_age,
        preterm_births_28_32w,
        preterm_births_32_37w,
        coalesce(preterm_births_28_32w, 0) + coalesce(preterm_births_32_37w, 0)       as preterm_births_total,
        apgar_less_7_at_5min,
        birth_weight_less_2500g,

        records_in_period,
        _loaded_at
    from counted
)

select
    *,
    extract(year from month_start)::int                     as report_year,
    extract(quarter from month_start)::int                  as report_quarter,
    extract(year from month_start)::int || '-Q'
        || extract(quarter from month_start)::int           as quarter_label,

    -- data-quality checks
    records_in_period > 1                                   as is_conflicting_duplicate,
    coalesce(live_births, 0) + coalesce(stillbirths, 0) <> coalesce(total_deliveries, 0)           as is_births_mismatch,

    coalesce(death_birth_asphyxia, 0) 
    + coalesce(death_prematurity, 0) 
    + coalesce(death_sepsis, 0)
    + coalesce(death_congenital, 0) 
    + coalesce(death_other, 0)
    <> coalesce(neonatal_deaths_total, 0)                            as is_death_cause_mismatch,

    -- only rows that pass is_conflicting_duplicate and is_births_mismatch is reportable 
    --while other exception will be confirmed from the client whether it should pass as reportable
    records_in_period = 1
        and coalesce(live_births, 0) + coalesce(stillbirths, 0) = coalesce(total_deliveries, 0)    as is_reportable
from typed