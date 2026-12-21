-- Gold: bulletin KPIs per quarter at national, province and tier level.
-- Feeds the KPI cards and trend charts. Rates are recalculated from summed
-- counts at each level. Incomplete quarters are kept but flagged.

with facts as (
    select * from {{ ref('facility_quarter_gold') }}
),

by_level as (
    select 'National' as geography_level, 'Rwanda' as geography, f.*
    from facts f
    union all
    select 'Province' as geography_level, province as geography, f.* from facts f
    union all
    select 'Tier' as geography_level, tier_level as geography, f.* from facts f
)

select
    geography_level,
    geography,
    report_year,
    report_quarter,
    quarter_label,
    make_date(report_year, (report_quarter - 1) * 3 + 1, 1)  as quarter_start,
    bool_and(is_complete_quarter)                   as is_complete_quarter,
    count(distinct facility_id)                     as facilities_reporting,
    sum(total_deliveries)                           as total_deliveries,
    sum(live_births)                                as live_births,
    sum(stillbirths)                                as stillbirths,
    sum(neonatal_deaths_total)                      as neonatal_deaths,
    round(1000.0 * sum(neonatal_deaths_total) / nullif(sum(live_births), 0), 1)
                                                    as neonatal_mortality_rate,
    round(1000.0 * sum(neonatal_deaths_0_7d) / nullif(sum(live_births), 0), 1)
                                                    as early_neonatal_mortality_rate,
    round(1000.0 * sum(stillbirths) / nullif(sum(total_deliveries), 0), 1)
                                                    as stillbirth_rate,
    round(100.0 * sum(preterm_births) / nullif(sum(live_births), 0), 1)
                                                    as preterm_birth_pct,
    round(100.0 * sum(low_birth_weight) / nullif(sum(live_births), 0), 1)
                                                    as low_birth_weight_pct,
    round(100.0 * sum(apgar_below_7) / nullif(sum(live_births), 0), 1)
                                                    as apgar_below_7_pct
from by_level
group by geography_level, geography, report_year, report_quarter, quarter_label