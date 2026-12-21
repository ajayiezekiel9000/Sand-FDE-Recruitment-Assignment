-- Silver: referrals, oxygen, transport and supplies per facility.
-- Yes/No fields become booleans; the referral feedback rate becomes a decimal.
-- Not used in the v1 bulletin; ready for phase 2 analysis.

with src as (
    select * from {{ ref('operations_bronze') }}
)

select
    trim(facility_id)                                   as facility_id,
    avg_referral_time_hrs,
    referrals_out_monthly,
    referrals_in_monthly,
    oxygen_cylinders_available,
    oxygen_concentrators,
    oxygen_plant = 'Yes'                                as has_oxygen_plant,
    ambulance_available = 'Yes'                         as has_ambulance,
    kangaroo_care_practiced,
    essential_drugs_stockouts_days,
    antibiotics_available,
    surfactant_available = 'Yes'                        as has_surfactant,
    (nullif(replace(trim(referral_feedback_rate), '%', ''), '')::numeric / 100)::numeric(5,4)
                                                        as referral_feedback_rate,
    _loaded_at
from src