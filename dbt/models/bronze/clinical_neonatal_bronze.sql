
-- Bronze: clinical_neonatal exactly as received from the raw landing zone.
-- No cleaning or type changes here; that happens in silver.
-- Two audit columns record when the data was loaded and where it came from.
-- Prototype source: clinical_neonatal.csv loaded by `dbt seed`.
-- Production source: the DHIS2 / MoH extract written to raw.clinical_neonatal.

select
    *,
    current_timestamp as _loaded_at,
    'clinical_neonatal.csv' as _source_file
from {{ source('raw', 'clinical_neonatal') }}