-- Gold: bulletin facts per facility per quarter.
--
-- Only reportable rows are used (is_reportable = true), so the conflicting
-- January and March records never reach the bulletin.
-- Numerators and denominators are kept alongside every rate, so Superset can
-- re-aggregate correctly: a district or national rate is sum(deaths) /
-- sum(live births), never an average of facility rates.

with monthly as (
    select * from {{ ref('clinical_neonatal_silver') }}
    where is_reportable
),

facilities as (
    select * from {{ ref('facilities_silver') }}
),

-- months available per quarter across the whole extract, to mark complete quarters
quarter_months as (
    select
        quarter_label,
        count(distinct reporting_month) as months_in_extract
    from monthly
    group by quarter_label
),

facility_quarter as (
    select
        facility_id,
        report_year,
        report_quarter,
        quarter_label,
        count(*)                        as months_reported,
        sum(total_deliveries)           as total_deliveries,
        sum(live_births)                as live_births,
        sum(stillbirths)                as stillbirths,
        sum(neonatal_deaths_0_7d)       as neonatal_deaths_0_7d,
        sum(neonatal_deaths_8_28d)      as neonatal_deaths_8_28d,
        sum(neonatal_deaths_total)      as neonatal_deaths_total,
        sum(death_birth_asphyxia)       as death_birth_asphyxia,
        sum(death_prematurity)          as death_prematurity,
        sum(death_sepsis)               as death_sepsis,
        sum(death_congenital)           as death_congenital,
        sum(death_other)                as death_other,
        sum(preterm_births_total)       as preterm_births,
        sum(birth_weight_less_2500g)    as low_birth_weight,
        sum(apgar_less_7_at_5min)       as apgar_below_7
    from monthly
    group by facility_id, report_year, report_quarter, quarter_label
)

select
    fq.facility_id,
    f.facility_name,
    f.district,
    f.province,
    f.tier_level,
    fq.report_year,
    fq.report_quarter,
    fq.quarter_label,
    make_date(fq.report_year, (fq.report_quarter - 1) * 3 + 1, 1)  as quarter_start,
    fq.months_reported,
    qm.months_in_extract,
    qm.months_in_extract = 3            as is_complete_quarter,

    fq.total_deliveries,
    fq.live_births,
    fq.stillbirths,
    fq.neonatal_deaths_0_7d,
    fq.neonatal_deaths_8_28d,
    fq.neonatal_deaths_total,
    fq.death_birth_asphyxia,
    fq.death_prematurity,
    fq.death_sepsis,
    fq.death_congenital,
    fq.death_other,
    fq.preterm_births,
    fq.low_birth_weight,
    fq.apgar_below_7,

    -- rates (per 1,000 or %), facility level
    round(1000.0 * fq.neonatal_deaths_total / nullif(fq.live_births, 0), 1)
                                        as neonatal_mortality_rate,      -- per 1,000 live births
    round(1000.0 * fq.neonatal_deaths_0_7d / nullif(fq.live_births, 0), 1)
                                        as early_neonatal_mortality_rate, -- per 1,000 live births
    round(1000.0 * fq.stillbirths / nullif(fq.total_deliveries, 0), 1)
                                        as stillbirth_rate,              -- per 1,000 births
    round(100.0 * fq.preterm_births / nullif(fq.live_births, 0), 1)
                                        as preterm_birth_pct,
    round(100.0 * fq.low_birth_weight / nullif(fq.live_births, 0), 1)
                                        as low_birth_weight_pct,
    round(100.0 * fq.apgar_below_7 / nullif(fq.live_births, 0), 1)
                                        as apgar_below_7_pct
from facility_quarter fq
join facilities f using (facility_id)
join quarter_months qm using (quarter_label)