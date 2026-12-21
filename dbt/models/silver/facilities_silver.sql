-- Silver: facility master list, cleaned and checked.
-- Adds the facility type stated in the name, plus flags for problems the
-- reviewer should see. Flags never drop rows; they are listed in dq_flags_silver.

with src as (
    select * from {{ ref('facilities_bronze') }}
),

typed as (
    select
        trim(facility_id)                       as facility_id,
        trim(facility_name)                     as facility_name,
        trim(district)                          as district,
        trim(province)                          as province,
        trim(tier_level)                        as tier_level,

        -- the name says "Hospital" or "Health Center"; tier_level may disagree, ilike is used here for case insensitive string matching.
        case
            when facility_name ilike '%hospital%'      
            then 'Hospital'
            when (facility_name ilike '%health center%' or facility_name ilike '%health centre%') 
            then 'Health Center'
        end                                     as facility_type_from_name,

        gps_lat,
        gps_lon,

        nicu_available,
        nicu_beds,
        incubators_functional,
        incubators_total,
        radiant_warmers,
        phototherapy_units,
        cpap_machines,
        resuscitation_tables,
        kangaroo_care_space,
        electricity_reliable = 'Yes'            as has_reliable_electricity,
        backup_generator = 'Yes'                as has_backup_generator,
        _loaded_at
    from src
)

select
    *,

    -- A health center should sit at Health Center tier; a hospital should not.
    -- Staffing, NICUs and delivery volume follow tier_level, so when the two disagree
    -- the it is treated as wrong.
    (facility_type_from_name = 'Health Center' and tier_level <> 'Health Center')
     or (facility_type_from_name = 'Hospital' and tier_level = 'Health Center')
                                                as is_type_tier_mismatch,

    -- Approximate bounding box of Rwanda (lat -2.84 to -1.05, lon 28.86 to 30.90)
    not (gps_lat between -2.84 and -1.05 and gps_lon between 28.86 and 30.90)
                                                as is_gps_outside_rwanda,

    -- NICU reported as available but with no beds
    (nicu_available = 'Yes' and coalesce(nicu_beds, 0) = 0)
                                                as is_nicu_inconsistent,

    coalesce(incubators_functional, 0) > coalesce(incubators_total, 0)    as is_incubator_count_invalid
from typed