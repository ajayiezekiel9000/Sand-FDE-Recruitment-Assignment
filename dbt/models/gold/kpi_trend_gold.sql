-- Gold: latest complete quarter vs the previous complete quarter, one row per
-- geography and metric. The quarters are found from the data, not hard-coded:
-- with this extract they are 2024-Q3 vs 2024-Q2 (Q1 has conflicting months,
-- Q4 is missing December).

with kpis as (
    select * from {{ ref('kpi_quarterly_gold') }}
),

complete_quarters as (
    select distinct quarter_label,
           dense_rank() over (order by report_year desc, report_quarter desc) as recency
    from kpis
    where geography_level = 'National' and is_complete_quarter
),

current_q  as (select quarter_label from complete_quarters where recency = 1),
previous_q as (select quarter_label from complete_quarters where recency = 2),

long_format as (
    select geography_level, geography, quarter_label, metric, value
    from kpis
    cross join lateral (values
        ('Total deliveries',                         total_deliveries::numeric),
        ('Live births',                              live_births::numeric),
        ('Neonatal mortality rate (per 1,000 LB)',   neonatal_mortality_rate),
        ('Early neonatal mortality (per 1,000 LB)',  early_neonatal_mortality_rate),
        ('Stillbirth rate (per 1,000 births)',       stillbirth_rate),
        ('Preterm births (%)',                       preterm_birth_pct),
        ('Low birth weight (%)',                     low_birth_weight_pct),
        ('Apgar below 7 at 5 min (%)',               apgar_below_7_pct)
    ) as m(metric, value)
)

select
    c.geography_level,
    c.geography,
    c.metric,
    c.quarter_label                                   as current_quarter,
    p.quarter_label                                   as previous_quarter,
    c.value                                           as current_value,
    p.value                                           as previous_value,
    c.value - p.value                                 as absolute_change,
    round(100.0 * (c.value - p.value) / nullif(p.value, 0), 1)
                                                      as pct_change
from long_format c
join long_format p
  on  p.geography_level = c.geography_level
  and p.geography       = c.geography
  and p.metric          = c.metric
where c.quarter_label = (select quarter_label from current_q)
  and p.quarter_label = (select quarter_label from previous_q)