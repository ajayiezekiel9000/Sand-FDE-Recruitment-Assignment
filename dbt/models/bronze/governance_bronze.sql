-- Bronze: governance exactly as received from the raw landing zone.
-- No cleaning or type changes here; that happens in silver.
-- Two audit columns record when the data was loaded and where it came from.
-- Prototype source: governance.csv loaded by `dbt seed`.
-- Production source: the DHIS2 / MoH extract written to raw.governance.

select
    *,
    current_timestamp as _loaded_at,
    'governance.csv' as _source_file
from {{ source('raw', 'governance') }}