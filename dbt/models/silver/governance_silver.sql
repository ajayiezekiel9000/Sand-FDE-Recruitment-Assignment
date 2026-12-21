-- Silver: governance indicators with text percentages converted to decimals
-- ("63%" -> 0.63) and "Never" dates converted to null plus a flag.

{% set pct_cols = [
    'death_audits_conducted_pct',
    'staff_trained_on_protocol_pct',
    'hmis_reporting_completeness',
    'bag_mask_ventilation_competency',
    'thermal_care_protocol_compliance',
    'infection_prevention_score'
] %}

with src as (
    select * from {{ ref('governance_bronze') }}
)

select
    trim(facility_id)                                   as facility_id,
    newborn_protocol_exists,

    case when protocol_last_updated ~ '^\d{4}-\d{2}$'
         then protocol_last_updated
    end                                                 as protocol_last_updated,
    protocol_last_updated = 'Never'                     as protocol_never_updated,

    quality_improvement_active = 'Yes'                  as has_quality_improvement,
    supervision_visits_quarterly,

    {% for col in pct_cols %}
    (nullif(replace(trim({{ col }}), '%', ''), '')::numeric / 100)::numeric(5,4)
                                                        as {{ col }}{{ "," if not loop.last }}
    {% endfor %},

    _loaded_at
from src