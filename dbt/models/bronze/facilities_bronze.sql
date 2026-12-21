-- Bronze: facilities exactly as received from the raw landing zone.
-- No cleaning or type changes here; that happens in silver.
-- Two audit columns record when the data was loaded and where it came from.
-- Prototype source: facilities.csv loaded by `dbt seed`.
-- Production source: the DHIS2 / MoH extract written to raw.facilities.

select
    *,
    current_timestamp as _loaded_at,
    'facilities.csv' as _source_file
from {{ source('raw', 'facilities') }}