-- Gold: facility reporting performance for the bulletin.
--
-- Components available in this extract:
--   * extract completeness: reportable months / expected months (Jan-Nov 2024)
--   * HMIS reporting completeness: from the governance file (one snapshot value)
--   * timeliness: NOT in the extract. Comes from DHIS2 dataset completion
--     registrations in production; shown as null here.
--
-- The performance score is PROVISIONAL until its definition is agreed with the
-- MoH: the average of the available components, scaled 0-100.

with monthly as (
    select * from {{ ref('clinical_neonatal_silver') }}
),

facilities as (
    select * from {{ ref('facilities_silver') }}
),

governance as (
    select * from {{ ref('governance_silver') }}
),

expected as (
    select
        count(*) as months_expected
    from generate_series(
        (select min(month_start) from monthly),
        (select max(month_start) from monthly),
        interval '1 month'
    )
),

received as (
    select
        facility_id,
        count(distinct reporting_month)                         as months_received,
        count(distinct reporting_month) filter (where is_reportable)
                                                                as months_reportable,
        count(distinct reporting_month) filter (where is_conflicting_duplicate)
                                                                as months_conflicting
    from monthly
    group by facility_id
),

scored as (
    select
        f.facility_id,
        f.facility_name,
        f.district,
        f.province,
        f.tier_level,
        e.months_expected,
        r.months_received,
        r.months_reportable,
        r.months_conflicting,
        e.months_expected - r.months_received                   as months_missing,
        round(r.months_reportable::numeric / e.months_expected, 4)
                                                                as extract_completeness,
        g.hmis_reporting_completeness,
        null::numeric                                           as reporting_timeliness,
        round(100 * (
            round(r.months_reportable::numeric / e.months_expected, 4)
            + g.hmis_reporting_completeness
        ) / 2, 1)                                               as performance_score
    from facilities f
    cross join expected e
    left join received r using (facility_id)
    left join governance g using (facility_id)
)

select
    *,
    case
        when performance_score >= 80 then 'Good'
        when performance_score >= 60 then 'Fair'
        else 'Poor'
    end                                                         as performance_band
from scored