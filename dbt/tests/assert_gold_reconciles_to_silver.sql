-- Reconciliation test: national deliveries, live births and neonatal deaths in
-- the gold KPIs must equal the totals of reportable rows in silver, quarter by
-- quarter. Returns rows only when they differ, so any row = a failed test.

with silver_totals as (
    select
        quarter_label,
        sum(total_deliveries)      as deliveries,
        sum(live_births)           as live_births,
        sum(neonatal_deaths_total) as neonatal_deaths
    from {{ ref('clinical_neonatal_silver') }}
    where is_reportable
    group by quarter_label
),

gold_totals as (
    select
        quarter_label,
        total_deliveries as deliveries,
        live_births,
        neonatal_deaths
    from {{ ref('kpi_quarterly_gold') }}
    where geography_level = 'National'
)

select
    coalesce(s.quarter_label, g.quarter_label) as quarter_label,
    s.deliveries      as silver_deliveries,
    g.deliveries      as gold_deliveries,
    s.live_births     as silver_live_births,
    g.live_births     as gold_live_births,
    s.neonatal_deaths as silver_neonatal_deaths,
    g.neonatal_deaths as gold_neonatal_deaths
from silver_totals s
full outer join gold_totals g using (quarter_label)
where s.deliveries      is distinct from g.deliveries
   or s.live_births     is distinct from g.live_births
   or s.neonatal_deaths is distinct from g.neonatal_deaths