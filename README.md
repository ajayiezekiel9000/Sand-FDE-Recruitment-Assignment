# Quarterly Health Bulletin – dbt pipeline

A dbt + PostgreSQL pipeline that turns Ministry of Health facility extracts into a quarterly **maternal and newborn health bulletin** for Rwanda. It uses a bronze, silver and gold (medallion) layout. Data-quality issues are flagged for a reviewer instead of being silently dropped, and the gold tables feed an Apache Superset dashboard.

## Stack

| Component  | Purpose                                   | Local address           |
|------------|-------------------------------------------|-------------------------|
| PostgreSQL 16 | Warehouse (`health` database)          | `localhost:5432`        |
| dbt Core 1.12 + dbt-postgres 1.11 | Transformations and tests        | n/a                     |
| pgAdmin 4  | Browse the database                       | http://localhost:5050   |
| Superset 4.1.1 | Bulletin dashboard                    | http://localhost:8088   |

Python 3.12 dependencies are managed with [uv](https://docs.astral.sh/uv/) (`pyproject.toml`, `uv.lock`).

## Repository layout

```
.
├── docker-compose.yml        # postgres, pgadmin, superset
├── superset/
│   ├── Dockerfile            # Superset image + psycopg2 driver
│   └── dashboard_export.zip  # bulletin dashboard (import in step 5)
├── output/                   # bulletin PDF/JPG, dbt lineage graph
├── pyproject.toml / uv.lock  # Python deps (dbt-postgres)
└── dbt/
    ├── dbt_project.yml       # project "bulletin": schemas and materializations
    ├── profiles.yml          # local Postgres connection (dev target)
    ├── macros/generate_schema_name.sql
    ├── seeds/                # the five source CSVs (raw landing zone)
    ├── models/
    │   ├── bronze/           # raw data + audit columns, sources.yml
    │   ├── silver/           # typed, cleaned, DQ-flagged
    │   └── gold/             # bulletin-ready facts and KPIs
    └── tests/                # singular tests (reconciliation)
```

## Prerequisites

- [Docker Desktop](https://www.docker.com/products/docker-desktop/), running. On Windows it also needs WSL 2.
- [uv](https://docs.astral.sh/uv/) for Python dependencies.


## Quick start

```bash
# 1. Start Postgres, pgAdmin and Superset
docker compose up -d

# 2. Install dbt
uv sync

# 3. Build everything (from the dbt/ folder, using the bundled profiles.yml)
cd dbt
uv run dbt debug --profiles-dir .
uv run dbt build --profiles-dir .

# 4. Open Superset on http://localhost:8088  → username: admin / password:admin
# 5. Import the dashboard
# View all in Dashboards Area → Import (top right) → superset/dashboard_export.zip
# Enter the  database password `bulletin` when prompted. The import brings in the datasets, so nothing needs re-pointing.

```

`dbt build` runs every model and test in dependency order. To regenerate the docs site:

```bash
uv run dbt docs generate --profiles-dir . && uv run dbt docs serve --profiles-dir .
```

### Default credentials (local demo only)

| Service  | User                | Password   |
|----------|---------------------|------------|
| Postgres | `bulletin`          | `bulletin` |
| pgAdmin  | `admin@example.com` | `admin`    |
| Superset | `admin`             | `admin`    |


## Data sources

The five CSVs in `dbt/seeds/` are loaded unchanged into the `raw` schema by `dbt seed`. Text-encoded fields such as `"63%"`, `"Never"` and `YYYY-MM` are kept as `varchar` there and parsed in silver.

| Seed                  | Grain                    | Contents                                         |
|-----------------------|--------------------------|--------------------------------------------------|
| `facilities`          | one row per facility     | Location, tier, NICU and newborn-care equipment  |
| `clinical_neonatal`   | facility × month (January to November 2024)  | Deliveries, births, deaths by cause, preterm, LBW, Apgar |
| `governance`          | one row per facility     | Protocols, audits, HMIS completeness, QI scores  |
| `healthcare_workers`  | one row per facility     | Staffing and training                            |
| `operations`          | one row per facility     | Referrals, oxygen, transport, supplies           |

In production the same `raw` tables would be written by a scheduled DHIS2 Web API ingestion job. Nothing downstream would need to change.

## Model layers

All schemas are created with their exact names (`raw`, `bronze`, `silver`, `gold`). The `generate_schema_name` macro stops dbt from adding the target schema as a prefix.

### Bronze (`bronze`, tables)
Each table is a copy of its `raw` source with two audit columns added: `_loaded_at` and `_source_file`. No cleaning happens here.

### Silver (`silver`, views, except `dq_flags_silver`, which is a table)

| Model                        | What it does |
|------------------------------|--------------|
| `facilities_silver`          | Trims text, derives `facility_type_from_name`, and flags tier/name mismatches, GPS points outside Rwanda, NICUs with 0 beds, and functional incubators > total |
| `clinical_neonatal_silver`   | Parses months, adds total deaths/preterm counts, year/quarter labels, DQ flags and `is_reportable` |
| `governance_silver`          | Converts `"63%"` to `0.63`, and `"Never"` to null plus a flag |
| `healthcare_workers_silver`  | Parses training dates; ready for phase 2 |
| `operations_silver`          | Converts Yes/No to booleans and the feedback rate to a decimal; ready for phase 2 |
| `dq_flags_silver`            | One row per data-quality issue, with severity, for review before sign-off |

**Reportability rule:** a monthly clinical row reaches the bulletin only when it is the single record for its facility and month **and** `live_births + stillbirths = total_deliveries`.

**Duplicate periods:** 2024-01 and 2024-03 arrive twice per facility with different values, and the extract has no timestamp or version to choose between them. Both copies are kept, flagged `is_conflicting_duplicate`, and excluded until the data owner confirms which is correct.

**DQ severities in `dq_flags_silver`:**

| Severity | Meaning | Checks |
|----------|---------|--------|
| high     | Excluded from bulletin figures (row, or the whole quarter for missing months) | `conflicting_duplicate_period`, `missing_period`, `births_mismatch` |
| medium   | Still reported, but grouping or mapping may be wrong | `death_cause_mismatch`, `facility_type_tier_mismatch` |
| low      | Informational for the data owner | `gps_outside_rwanda`, `nicu_inconsistent`, `incubator_count_invalid` |

### Gold (`gold`, tables)

| Model                       | Grain | Use |
|-----------------------------|-------|-----|
| `facility_quarter_gold`     | facility × quarter | Core fact table: summed counts plus facility-level rates; `is_complete_quarter` flag |
| `kpi_quarterly_gold`        | geography level (National / Province / Tier) × quarter | KPI cards and trend charts |
| `kpi_trend_gold`            | geography × metric | Latest complete quarter vs the previous one (absolute and % change) |
| `top10_facilities_gold`     | 10 rows | Top facilities by deliveries in the latest complete quarter |
| `facility_performance_gold` | facility | Reporting performance score (0–100) and Good / Fair / Poor band |

Design notes:
- **Rates are recomputed from counts at every level.** A district or national rate is `sum(deaths) / sum(live births)`, never an average of facility rates. Numerators and denominators are kept next to every rate so Superset can re-aggregate correctly.
- **Quarters are chosen from the data, not hard-coded.** With this extract the comparison is 2024-Q3 vs 2024-Q2: Q1 has conflicting months, and Q4 is missing December.
- **The performance score is provisional.** It averages extract completeness and HMIS reporting completeness. Timeliness is not in the extract, so it is left null until it is sourced from DHIS2 dataset completion registrations and the definition is agreed with the MoH.

### KPI definitions

| KPI | Formula |
|-----|---------|
| Neonatal mortality rate | neonatal deaths (0–28 d) / live births × 1,000 |
| Early neonatal mortality rate | deaths 0–7 d / live births × 1,000 |
| Stillbirth rate | stillbirths / total deliveries × 1,000 |
| Preterm births (%) | preterm births (28–37 w) / live births × 100 |
| Low birth weight (%) | births < 2,500 g / live births × 100 |
| Apgar < 7 at 5 min (%) | births with Apgar < 7 / live births × 100 |

## Testing

- **Source contract tests** (`models/bronze/sources.yml`): keys are unique and not null, and foreign keys point to existing facilities. These fail the build. Value-set checks are set to `warn`, so bad values get reported without stopping the pipeline.
- **Model tests** (`schema.yml` in silver and gold): grain uniqueness, not-null checks and accepted values on derived fields.
- **Reconciliation test** (`tests/assert_gold_reconciles_to_silver.sql`): national gold totals for deliveries, live births and neonatal deaths must equal the silver totals of reportable rows, quarter by quarter.

Run only the tests:

```bash
uv run dbt test --profiles-dir .
```

## Known limitations and next steps

- Conflicting January and March records stay excluded until the data owner resolves them, so Q1 is incomplete.
- December 2024 is missing, so Q4 is incomplete.
- The performance score definition and the timeliness component still need to be agreed with the MoH.
- `healthcare_workers_silver` and `operations_silver` are modelled but not yet used in the bulletin (phase 2).
- The production plan replaces `dbt seed` with DHIS2 Web API ingestion into the same `raw` tables.
