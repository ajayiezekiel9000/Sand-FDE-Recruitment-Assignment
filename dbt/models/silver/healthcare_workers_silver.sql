-- Silver: staffing per facility. "Never" training dates become null plus a flag.
-- Not used in the v1 bulletin; ready for phase 2 analysis.

with src as (
    select * from {{ ref('healthcare_workers_bronze') }}
)

select
    trim(facility_id)                                   as facility_id,
    total_nurses,
    neonatal_trained_nurses,
    midwives,
    obstetricians,
    pediatricians,
    neonatologists,
    anesthetists,

    case when last_neonatal_training_date ~ '^\d{4}-\d{2}$'
         then last_neonatal_training_date
    end                                                 as last_neonatal_training_date,
    last_neonatal_training_date = 'Never'               as never_trained_neonatal,

    staff_per_delivery_2024,
    night_shift_coverage,
    _loaded_at
from src