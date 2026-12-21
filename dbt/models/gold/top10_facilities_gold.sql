-- Gold: top 10 facilities by deliveries in the latest complete quarter,
-- with the change against the previous complete quarter.
-- Ties are broken by facility_id so the list is always exactly 10 rows.

with facts as (
    select * from {{ ref('facility_quarter_gold') }}
),

complete_quarters as (
    select distinct quarter_label,
           dense_rank() over (order by report_year desc, report_quarter desc) as recency
    from facts
    where is_complete_quarter
),

current_q as (
    select f.*
    from facts f
    join complete_quarters q using (quarter_label)
    where q.recency = 1
),

previous_q as (
    select f.facility_id, f.total_deliveries
    from facts f
    join complete_quarters q using (quarter_label)
    where q.recency = 2
),

ranked as (
    select
        c.*,
        p.total_deliveries as previous_quarter_deliveries,
        row_number() over (order by c.total_deliveries desc, c.facility_id) as volume_rank
    from current_q c
    left join previous_q p using (facility_id)
)

select
    volume_rank,
    facility_id,
    facility_name,
    district,
    province,
    tier_level,
    quarter_label,
    total_deliveries,
    previous_quarter_deliveries,
    round(100.0 * (total_deliveries - previous_quarter_deliveries)
          / nullif(previous_quarter_deliveries, 0), 1)      as deliveries_pct_change,
    live_births,
    neonatal_mortality_rate,
    stillbirth_rate
from ranked
where volume_rank <= 10