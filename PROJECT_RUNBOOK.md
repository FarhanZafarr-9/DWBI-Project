# Project Runbook & Handover

**Project:** Null Pointers — Aviation Reliability & Performance Data Warehouse (DL3004)
**Repository:** <https://github.com/FarhanZafarr-9/DWBI-Project.git>
**Document purpose:** one file that lets a teammate clone, download, rebuild, verify, deploy and hand over this project without the original laptop.
**Last verified state:** data availability checked 2026-11-17; Phase 3 SQL/reports committed 2026-12-02.

> If you only read two sections, read **§5 (fresh rebuild)** and **§14 (deliverables)**.
> If you have to present tomorrow, use **§6 (restore a dump)** instead of rebuilding.

---

## Contents

1. [What this project is](#1-what-this-project-is)
2. [Repository map](#2-repository-map)
3. [What was downloaded, and exactly where from](#3-what-was-downloaded-and-exactly-where-from)
4. [Prerequisites](#4-prerequisites)
5. [Fresh-clone full rebuild](#5-fresh-clone-full-rebuild)
6. [Fast handover: restore a dump](#6-fast-handover-restore-a-dump)
7. [Run order at a glance](#7-run-order-at-a-glance)
8. [Verification: expected counts and DQ](#8-verification-expected-counts-and-dq)
9. [Running a bigger sample](#9-running-a-bigger-sample)
10. [Re-running and monthly refresh](#10-re-running-and-monthly-refresh)
11. [Deployment options](#11-deployment-options)
12. [Monitoring, logs and failure recovery](#12-monitoring-logs-and-failure-recovery)
13. [Security and secrets](#13-security-and-secrets)
14. [Deliverables: in the repo vs still to generate](#14-deliverables-in-the-repo-vs-still-to-generate)
15. [Known limitations and caveats](#15-known-limitations-and-caveats)
16. [Troubleshooting](#16-troubleshooting)
17. [Teammate acceptance checklist](#17-teammate-acceptance-checklist)
18. [Where to read more](#18-where-to-read-more)

---

## 1. What this project is

A PostgreSQL data warehouse that joins four US aviation sources so a manager can answer two questions together:

- **What affects aviation?** Carrier, weather, air-traffic (NAS), security, late aircraft, congestion, aircraft age/model, schedule.
- **How does it affect passengers?** Departure/arrival delay, cancellations, route demand, load factor, high-demand low-reliability routes.

The warehouse has three schemas:

| Schema | Contents |
|---|---|
| `project_staging` | Raw staging, clean staging, ETL audit, rejected rows, DQ results |
| `project_dw` | 8 conformed dimensions, 4 fact tables, partitions and indexes |
| `project_reporting` | Gold-layer views used by the analytics, OLAP and Power BI layers |

Coverage is **2025-01 to 2026-08 (20 months)**. The two large flight-based facts are a deterministic **25% sample**; dimensions, T-100 demand and weather are full loads.

### 1.1 Data model at a glance

| Object | Grain | Rows (standard build) |
|---|---|---:|
| `dim_date` | one calendar day | 731 |
| `dim_time` | one hour of day | 25 |
| `dim_airline` | one reporting carrier | 15 |
| `dim_airport` | one airport | 2,036 |
| `dim_route` | one origin-destination pair | 7,345 |
| `dim_aircraft` | one tail number / registry row | 319,418 |
| `dim_flight_status` | on-time / delayed / cancelled / diverted / unknown | 5 |
| `dim_weather_condition` | clear / precipitation / unknown | 3 |
| `fact_flight` | one operated flight, **25% sample** | 2,932,587 |
| `fact_route_demand` | carrier-route-month (T-100, `CLASS = F`) | 232,281 |
| `fact_airport_weather` | airport-local-hour observation | 171,047 |
| `fact_aircraft_route` | date-aircraft-route-airline, **25% sample** | 2,912,318 |

Four conformed dimensions — **Date, Airport, Airline, Route** — are the join points across the otherwise separate processes.

### 1.2 Business rules already encoded

- A flight is `DELAYED` when **arrival delay ≥ 15 minutes**; otherwise `ON_TIME`.
- Cancelled and diverted flights keep their status and have **NULL delay measures**.
- Cause shares use the five cause-minute columns on non-cancelled, non-diverted flights, not flight counts.
- Weather is converted from UTC to airport **local** time in ETL; local dates outside `dim_date` are excluded.
- `-1` is the Unknown member in every dimension. It is retained for audit and filtered inside every Gold view.
- No fare data and no customer entity exist, so Revenue is represented by **Passengers/Seats** and Customers by **Routes/Airports served**.

---

## 2. Repository map

```text
DWBI-Project/
├── README.md                      # overview, architecture, quick start
├── PROJECT_RUNBOOK.md             # this handover guide
├── PROJECT_CONTEXT.md             # working context and source caveats
├── SUBMISSION_REPORT.md           # Phase 2 load + validation summary
├── reference.md                   # Phase 1 intent → Phase 2 results → Phase 3 handover
├── PHASE2_EVALUATION_PREP.md      # evaluation questions and verified evidence
├── Phase1/
│   ├── 01_Project_Documentation/  # proposal, requirements, schema, data dictionary
│   └── 02_Data_Pack/
│       ├── scripts/               # 00 build reference, 01/03 download, 02/04 verify
│       ├── data/reference/        # committed seed CSVs
│       ├── data/raw_data/         # downloaded sources (gitignored)
│       └── data/cleaned_data/     # flat CSVs for staging (gitignored)
├── Phase2/
│   ├── etl_python/05_prepare_staging.py
│   ├── 00_create_database.sql     # CREATE DATABASE aviation_dw
│   ├── 01_create_schemas.sql
│   ├── 02_staging_tables.sql
│   ├── 03_dw_tables.sql
│   ├── 04_seed_dimensions.sql
│   ├── 05_staging_loads.sql       # raw → clean
│   ├── 06_dimension_loads.sql
│   ├── 07_fact_loads.sql
│   ├── 08_performance_baseline.sql
│   ├── 09_data_quality_checks.sql
│   ├── 99_reset_database.sql      # destructive schema reset
│   └── DATA_CLEANING_REPORT.md / DATA_QUALITY_REPORT.md + PDFs
├── Phase3/
│   ├── 01_analytical_queries.sql
│   ├── 02_olap_queries.sql
│   ├── 03_reporting_views.sql
│   ├── 04_factor_analysis_views.sql
│   ├── 05_indexing_queries.sql
│   ├── Docs/                      # Markdown sources: insights, indexing report, dashboard spec, outline, evaluation prep
│   ├── Reports/                   # generated PDFs (Business Insights, Delay Factors, Indexing, Passenger Impact, Evaluation Prep)
│   ├── PowerBI_Dashboard/         # .pbip project, TMDL model, three report pages, screenshots
│   └── Presentation/              # final PPTX + presentation prep PDF
├── Planning/                      # gap checklists, plans, lab handouts
└── Sample SQLS/                   # teammate-owned lab reference; untracked, do not edit
```

**Never edit `Sample SQLS/`** — it belongs to another student (`23L-2589`) and is only a style reference. It is not part of the warehouse and must not be executed against `aviation_dw`.

---

## 3. What was downloaded, and exactly where from

### 3.1 Source summary

| Source | What it supplies | Coverage used | Local destination | Approx. size |
|---|---|---|---|---:|
| BTS On-Time Performance | Flight operations, delays, cancellations, cause minutes | 2025 M1–M12 + 2026 M1–M8 | `Phase1/02_Data_Pack/data/raw_data/bts_ontime/` | 0.56 GB |
| BTS T-100 Domestic Segment | Passengers, seats, departures per carrier-route-month | 2025 M1–M12 + 2026 M1–M8 | `.../raw_data/bts_t100/` | 0.02 GB |
| NOAA Global Hourly (ISD) | Temperature, visibility, wind, precipitation | 2025 only, 30 airports, ends 2025-08-27 | `.../raw_data/noaa/` | 0.15 GB |
| FAA Aircraft Registry | Aircraft master, model reference, deregistration | One current snapshot | `.../raw_data/faa/` | 0.52 GB |
| BTS DB1B Market | Ticket-market fare sample | 2025 Q1–Q2 only, **not loaded** | `.../raw_data/bts_db1b/` | 0.19 GB |
| Reference seeds | Airport list, date dimension, holiday list, top-30 weather airports | Committed | `Phase1/02_Data_Pack/data/reference/` | < 1 MB |

Raw downloads total roughly **1.4 GB**. The generated staging CSVs add roughly **1.4 GB**. The loaded database is **6.4 GB** at the standard 25% sample.

### 3.2 Exact download commands and URLs

The verified downloader is `Phase1/02_Data_Pack/scripts/03_download_all_years.py`. It is resumable: existing non-empty files are skipped, downloads go to `.part` first, and every result is written to `data/raw_data/DOWNLOAD_MANIFEST.json`.

```bash
python Phase1/02_Data_Pack/scripts/03_download_all_years.py all
```

Individual groups:

```bash
python Phase1/02_Data_Pack/scripts/03_download_all_years.py ontime
python Phase1/02_Data_Pack/scripts/03_download_all_years.py db1b
python Phase1/02_Data_Pack/scripts/03_download_all_years.py faa
python Phase1/02_Data_Pack/scripts/03_download_all_years.py noaa
```

URL patterns used by the script:

| Source | URL pattern | Local filename |
|---|---|---|
| BTS On-Time | `https://transtats.bts.gov/PREZIP/On_Time_Reporting_Carrier_On_Time_Performance_1987_present_{year}_{month}.zip` | `bts_ontime/ontime_{year}_{month}.zip` |
| BTS DB1B | `https://transtats.bts.gov/PREZIP/Origin_and_Destination_Survey_DB1BMarket_{year}_{quarter}.zip` | `bts_db1b/db1b_market_{year}_q{quarter}.zip` |
| FAA | `https://registry.faa.gov/database/ReleasableAircraft.zip` | `faa/ReleasableAircraft.zip` |
| NOAA station history | `https://www.ncei.noaa.gov/pub/data/noaa/isd-history.csv` | `noaa/isd-history.csv` |
| NOAA station-year | `https://noaa-global-hourly-pds.s3.amazonaws.com/2025/{USAF}{WBAN}.csv` | `noaa/{ICAO}_2025.csv` |

The NOAA script reads the top-30 airport list from `data/reference/weather_airports_top30.csv`, finds each airport's latest US station in `isd-history.csv`, and downloads that station's 2025 file. It produces **30 station files**; the weather fact is built from them.

The FAA zip is extracted automatically to:

```text
faa/MASTER.txt       (~196 MB)
faa/ACFTREF.txt      (~15 MB)
faa/DEREG.txt        (~278 MB)
```

### 3.3 T-100 is manual — there is no bulk URL

T-100 Domestic Segment must be downloaded from the TranStats form:

1. Open TranStats → **Air Carrier Statistics (Form 41 Traffic)** → **T-100 Domestic Segment (U.S. Carriers Only)** → **Download** (`DL_SelectFields.aspx`).
2. Select **All Carriers**, **Domestic Segment**, and **All Months**.
3. Select at least these fields: `Year`, `Month`, `UniqueCarrier`, `Origin`, `Dest`, `DepScheduled`, `DepPerformed`, `Seats`, `Passengers`, `Distance`, `Class`.
4. Download one file per year and place them here:

```text
Phase1/02_Data_Pack/data/raw_data/bts_t100/t100_segment_2025.zip
Phase1/02_Data_Pack/data/raw_data/bts_t100/t100_segment_2026.zip
```

Expected contents: 2025 = 458,768 rows (all 12 months), 2026 = 307,438 rows (M1–M8). Each zip contains `T_T100D_SEGMENT_ALL_CARRIER.csv` plus a documentation CSV. The prep script skips the documentation file and keeps only `CLASS = 'F'` because only scheduled passenger rows carry the passenger/seat totals used by `fact_route_demand`.

### 3.4 What each download becomes

| Raw source | Staging | Warehouse object |
|---|---|---|
| BTS On-Time zips | `stg_flight_raw` → `stg_flight_clean` | `fact_flight`, `fact_aircraft_route` |
| BTS T-100 zips | `stg_route_demand_raw` → `stg_route_demand_clean` | `fact_route_demand` |
| NOAA station CSVs | `stg_weather_raw` → `stg_weather_clean` | `fact_airport_weather` |
| FAA MASTER/ACFTREF/DEREG | `stg_faa_master_raw`, `stg_faa_acftref_raw` | `dim_aircraft` |
| Airport seed + holidays | `stg_airport_raw`, `stg_holiday_raw` | `dim_airport`, `dim_date` |
| Airline codes derived from On-Time | `stg_airline_raw` | `dim_airline` |

DB1B is downloaded for completeness but **no ETL step loads it**. The project has no fare analysis, so it is safe to skip the `db1b` download to save time.

### 3.5 Download availability and reproducibility caveats

- BTS On-Time 2026 currently ends in **August**; BTS publishes with a lag of roughly three months.
- BTS T-100 2026 also ends in **August**.
- NOAA has **no 2026 weather** in the Global Hourly bucket as of 2026-11-17. Weather analysis is therefore 2025-only, ending **2025-08-27**.
- DB1B is only 2025 Q1–Q2; it is unused.
- The FAA file is a **current snapshot**, not versioned by date. Re-downloading later can change aircraft attributes slightly and therefore `dim_aircraft` / `fact_aircraft_route` counts.
- BTS may revise published files. Exact row counts can drift slightly if you download months later; the DQ checks are the acceptance gate, not a byte-for-byte guarantee.
- Raw and cleaned data are **gitignored**. A fresh clone contains no source data.

---

## 4. Prerequisites

### 4.1 Tested environment

| Item | Tested / recommended |
|---|---|
| OS | Windows 10/11 (tested) or Linux (recommended for cron) |
| PostgreSQL | **18.6** tested; 16+ should work, 18 recommended |
| Python | 3.10+ (3.12 works); `python` on PATH |
| psql | Must be on PATH, or use the full Windows path |
| Disk | **25 GB free** for the standard 25% build; **60–80 GB** for a 50–100% rebuild |
| RAM | 8 GB minimum; 16 GB comfortable |
| Network | ~1.5 GB of downloads plus manual T-100 |
| Power BI | Power BI Desktop, only for the dashboard artefact |

The full build is I/O-heavy. Use an SSD, close other memory-heavy applications, and do not run it on battery power.

### 4.2 Python packages

```bash
python -m venv .venv

# Windows PowerShell
.venv\Scripts\Activate.ps1

# Linux / macOS
source .venv/bin/activate

pip install -r Phase1/02_Data_Pack/requirements.txt
```

The requirements are `pandas`, `requests`, `holidays`, `timezonefinder`. The Phase 2 staging prep script itself uses only the Python standard library, but the downloader/verifier and reference builder need the four packages.

### 4.3 PostgreSQL access

You need a role that can:

- create the `aviation_dw` database,
- create schemas, tables, partitions, indexes and views,
- run `COPY` / `\copy`.

For local development the `postgres` superuser is simplest. For a shared deployment, create a dedicated owner role and a separate read-only role for dashboards.

Create a `.pgpass` file on Linux/macOS or use `PGPASSWORD` on Windows. Do **not** commit passwords.

### 4.4 Run location

**Run every SQL script from the repository root.** `Phase2/05_staging_loads.sql` uses relative `\copy` paths such as:

```text
./Phase1/02_Data_Pack/data/cleaned_data/stg_flight_raw.csv
```

If you run from another directory, `\copy` fails with “No such file or directory.”

Use **psql**, not pgAdmin, for `05_staging_loads.sql` and any file containing `\copy` or `\echo`.

---

## 5. Fresh-clone full rebuild

This is the canonical path. It assumes an empty PostgreSQL instance and no existing `aviation_dw` database.

### 5.1 Clone and install

```bash
git clone https://github.com/FarhanZafarr-9/DWBI-Project.git
cd DWBI-Project
python -m venv .venv
# activate the venv for your OS, then:
pip install -r Phase1/02_Data_Pack/requirements.txt
```

### 5.2 Download the sources

```bash
python Phase1/02_Data_Pack/scripts/03_download_all_years.py all
```

Skip DB1B if you want a faster build:

```bash
python Phase1/02_Data_Pack/scripts/03_download_all_years.py ontime
python Phase1/02_Data_Pack/scripts/03_download_all_years.py faa
python Phase1/02_Data_Pack/scripts/03_download_all_years.py noaa
```

Then follow **§3.3** and place the two manual T-100 zips in `bts_t100/`.

### 5.3 Verify the download

```bash
python Phase1/02_Data_Pack/scripts/04_verify_all_years.py
```

This rewrites `Phase1/02_Data_Pack/DOWNLOAD_VERIFICATION.md` and prints the row counts, months present and file sizes. Check:

- On-Time 2025 has 12 months, 2026 has 8.
- T-100 has two zips with the expected month coverage.
- FAA has `MASTER.txt`, `ACFTREF.txt`, `DEREG.txt`.
- NOAA has 30 `K***_2025.csv` files.
- The script reports no missing/empty source groups.

If a download failed, re-run the same command. The downloader resumes and skips non-empty files.

### 5.4 Create the database and schemas

Set the connection details once. Windows PowerShell example:

```powershell
$env:PGPASSWORD = 'your-postgres-password'
$psql = 'C:\Program Files\PostgreSQL\18\bin\psql.exe'

& $psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres -f Phase2/00_create_database.sql
& $psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/01_create_schemas.sql
& $psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/02_staging_tables.sql
& $psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/03_dw_tables.sql
& $psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/04_seed_dimensions.sql
```

Linux/macOS equivalent:

```bash
export PGPASSWORD='your-postgres-password'
psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres      -f Phase2/00_create_database.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw   -f Phase2/01_create_schemas.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw   -f Phase2/02_staging_tables.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw   -f Phase2/03_dw_tables.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw   -f Phase2/04_seed_dimensions.sql
```

Notes:

- `00_create_database.sql` must connect to the default `postgres` database, not `aviation_dw`.
- `00` is **not** re-runnable if the database already exists. Use the reset procedure in §5.7.
- `-v ON_ERROR_STOP=1` is important: without it psql continues after an error and leaves a half-built warehouse.

### 5.5 Build the flat staging CSVs

```bash
python Phase2/etl_python/05_prepare_staging.py --batch-id 1
```

This reads the raw tree and writes eight files into:

```text
Phase1/02_Data_Pack/data/cleaned_data/
├── stg_flight_raw.csv
├── stg_route_demand_raw.csv
├── stg_weather_raw.csv
├── stg_faa_master_raw.csv
├── stg_faa_acftref_raw.csv
├── stg_airport_raw.csv
├── stg_airline_raw.csv
└── stg_holiday_raw.csv
```

The script never connects to PostgreSQL. It only builds CSV files. Column order matches `project_staging.stg_*_raw` exactly.

### 5.6 Load staging, dimensions and facts

Run from the repository root:

```bash
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/05_staging_loads.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/06_dimension_loads.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/07_fact_loads.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/08_performance_baseline.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/09_data_quality_checks.sql
```

`08` creates `project_perf.fact_flight_plain`, a second unpartitioned copy of `fact_flight`. It is **only** needed for the Phase 3 indexing experiments. Skip it if disk is tight; skip `Phase3/05_indexing_queries.sql` too.

**Batch-ID rule (important).** `05_staging_loads.sql` currently inserts `batch_id = 1` and records that value in the CSVs. For a full rebuild, run the Python step with `--batch-id 1`. If you pass a different ID, also edit the `VALUES (1, ...)` in `05_staging_loads.sql` to the same number. Otherwise `06`/`07` look for batch 1 and load the wrong (or no) rows.

### 5.7 Reset and rebuild

To wipe the schemas but keep the database:

```bash
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase2/99_reset_database.sql
```

Then rerun `01` → `09` (not `00`). To drop the database completely:

```bash
psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres -c "DROP DATABASE IF EXISTS aviation_dw WITH (FORCE);"
```

Then rerun the full sequence from `00`.

### 5.8 Build the Phase 3 layer

The Phase 3 files are **not** numbered in run order. Use this order:

```bash
# 1. Gold views (must exist before dashboard/reporting use)
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase3/03_reporting_views.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase3/04_factor_analysis_views.sql

# 2. Read-only analysis (safe to run any time)
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase3/01_analytical_queries.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase3/02_olap_queries.sql

# 3. Optional: indexing/join/partition experiments
#    Requires Phase2/08 to have created project_perf.fact_flight_plain.
psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f Phase3/05_indexing_queries.sql
```

`01`, `02` and `05` are read-only against warehouse data. `05` creates and drops indexes only on `project_perf.fact_flight_plain`; it does not change `project_dw`.

Views created:

- `project_reporting.vw_flight_monthly`
- `project_reporting.vw_route_reliability`
- `project_reporting.vw_airport_delay`
- `project_reporting.vw_route_demand_ranking`
- `project_reporting.vw_delay_cause_season`
- `project_reporting.vw_weather_delay`
- `project_reporting.vw_delay_cause_share`
- `project_reporting.vw_airport_demand`
- `project_reporting.vw_hourly_congestion_scaled`

---

## 6. Fast handover: restore a dump

For evaluation, **do not rebuild from the internet unless you have to**. A database dump is faster and avoids source drift.

On the original machine:

```bash
pg_dump -U postgres -Fc -d aviation_dw -f aviation_dw_2026-12-02.dump
```

The custom-format dump is smaller than the live database and includes all schemas, data, views, `project_perf` and DQ results. It is **not** committed to GitHub because of size.

On the teammate's machine:

```bash
# Create an empty database first.
psql -U postgres -d postgres -c "CREATE DATABASE aviation_dw ENCODING 'UTF8' TEMPLATE template0;"

# Restore into it.
pg_restore -U postgres -d aviation_dw --clean --if-exists --no-owner aviation_dw_2026-12-02.dump
```

Then run the Phase 3 views/queries if the dump does not include them:

```bash
psql -U postgres -d aviation_dw -f Phase3/03_reporting_views.sql
psql -U postgres -d aviation_dw -f Phase3/04_factor_analysis_views.sql
```

Handover bundle checklist:

- [ ] Git repository at the agreed commit (`39f9969` or later).
- [ ] `aviation_dw_*.dump` custom-format backup.
- [ ] `PROJECT_RUNBOOK.md` (this file).
- [ ] Power BI Project (`Phase3/PowerBI_Dashboard/PowerBI/Aviation.pbip`) and the three dashboard screenshots.
- [ ] Phase 2 PDFs (already in repo) and Phase 3 PDF/PPT artefacts.
- [ ] Database credentials communicated separately, never committed.
- [ ] A note of the exact dump date and any data caveats.

---

## 7. Run order at a glance

| # | Step | Command / file | Produces |
|---:|---|---|---|
| 0 | Clone + venv | `git clone`, `pip install -r ...` | Working copy |
| 1 | Download | `scripts/03_download_all_years.py all` | `raw_data/` |
| 2 | Manual T-100 | TranStats form → `bts_t100/` | Two T-100 zips |
| 3 | Verify downloads | `scripts/04_verify_all_years.py` | `DOWNLOAD_VERIFICATION.md` |
| 4 | Create database | `Phase2/00_create_database.sql` | `aviation_dw` |
| 5 | Create schemas | `Phase2/01_create_schemas.sql` | 3 schemas |
| 6 | Create tables | `Phase2/02_staging_tables.sql`, `03_dw_tables.sql` | Staging + DW + partitions |
| 7 | Seed unknowns | `Phase2/04_seed_dimensions.sql` | `-1` members |
| 8 | Flat CSVs | `python Phase2/etl_python/05_prepare_staging.py --batch-id 1` | 8 CSVs |
| 9 | Raw → clean | `Phase2/05_staging_loads.sql` | `stg_*_clean` |
| 10 | Dimensions | `Phase2/06_dimension_loads.sql` | 8 dimensions |
| 11 | Facts | `Phase2/07_fact_loads.sql` | 4 facts |
| 12 | Baseline copy | `Phase2/08_performance_baseline.sql` | `project_perf.fact_flight_plain` |
| 13 | DQ checks | `Phase2/09_data_quality_checks.sql` | `dq_check_result` |
| 14 | Gold views | `Phase3/03`, then `Phase3/04` | `project_reporting` views |
| 15 | Analytical/OLAP | `Phase3/01`, `Phase3/02` | Query evidence |
| 16 | Indexing evidence | `Phase3/05` | EXPLAIN output |

**Wrong order is the most common failure.** In particular, do not run `06`/`07` before `05`, do not run `05` before the Python CSV step, and do not run `Phase3/05` before `Phase2/08`.

---

## 8. Verification: expected counts and DQ

### 8.1 One-shot row-count check

Run this after `09`:

```sql
SELECT 'stg_flight_raw' AS object, count(*) AS rows FROM project_staging.stg_flight_raw
UNION ALL SELECT 'stg_flight_clean', count(*) FROM project_staging.stg_flight_clean
UNION ALL SELECT 'stg_route_demand_raw', count(*) FROM project_staging.stg_route_demand_raw
UNION ALL SELECT 'stg_route_demand_clean', count(*) FROM project_staging.stg_route_demand_clean
UNION ALL SELECT 'stg_weather_clean', count(*) FROM project_staging.stg_weather_clean
UNION ALL SELECT 'stg_aircraft_clean', count(*) FROM project_staging.stg_aircraft_clean
UNION ALL SELECT 'dim_date', count(*) FROM project_dw.dim_date
UNION ALL SELECT 'dim_time', count(*) FROM project_dw.dim_time
UNION ALL SELECT 'dim_airline', count(*) FROM project_dw.dim_airline
UNION ALL SELECT 'dim_airport', count(*) FROM project_dw.dim_airport
UNION ALL SELECT 'dim_route', count(*) FROM project_dw.dim_route
UNION ALL SELECT 'dim_aircraft', count(*) FROM project_dw.dim_aircraft
UNION ALL SELECT 'dim_flight_status', count(*) FROM project_dw.dim_flight_status
UNION ALL SELECT 'dim_weather_condition', count(*) FROM project_dw.dim_weather_condition
UNION ALL SELECT 'fact_flight', count(*) FROM project_dw.fact_flight
UNION ALL SELECT 'fact_route_demand', count(*) FROM project_dw.fact_route_demand
UNION ALL SELECT 'fact_airport_weather', count(*) FROM project_dw.fact_airport_weather
UNION ALL SELECT 'fact_aircraft_route', count(*) FROM project_dw.fact_aircraft_route
ORDER BY object;
```

Expected standard-build values:

| Object | Expected |
|---|---:|
| `stg_flight_raw` / `stg_flight_clean` | 11,730,351 / 11,730,351 |
| `stg_route_demand_raw` / `stg_route_demand_clean` | 766,206 / 601,435 |
| `stg_weather_clean` | 264,364 |
| `stg_aircraft_clean` | 319,417 |
| `dim_date` / `dim_time` / `dim_airline` / `dim_airport` | 731 / 25 / 15 / 2,036 |
| `dim_route` / `dim_aircraft` / `dim_flight_status` / `dim_weather_condition` | 7,345 / 319,418 / 5 / 3 |
| `fact_flight` | 2,932,587 |
| `fact_route_demand` | 232,281 |
| `fact_airport_weather` | 171,047 |
| `fact_aircraft_route` | 2,912,318 |

Small differences in FAA-derived rows can occur if the FAA snapshot changed. Large differences mean a load problem, not data drift.

### 8.2 DQ scorecard

```sql
SELECT count(*) AS checks,
       count(*) FILTER (WHERE passed) AS passed,
       count(*) FILTER (WHERE severity = 'WARN' AND NOT passed) AS warnings,
       count(*) FILTER (WHERE severity = 'FAIL' AND NOT passed) AS failures
FROM project_staging.dq_check_result;
```

Expected:

```text
checks | passed | warnings | failures
-------+--------+----------+----------
    30 |     30 |        0 |        0
```

List any failure:

```sql
SELECT check_name, severity, observed, expected, notes
FROM project_staging.dq_check_result
WHERE NOT passed
ORDER BY severity DESC, check_name;
```

Expected: **zero rows**.

Orphan check:

```sql
SELECT count(*) AS orphan_checks_not_zero
FROM project_staging.dq_check_result
WHERE check_name ILIKE '%orphan%'
  AND observed <> 0;
```

Expected: **0**. All 19 referential-integrity checks return zero orphan rows.

Reconciliation values to confirm:

- `fact_flight` matches the expected `raw_id % 4 = 0` sample: **2,932,587**.
- Distance sum matches: **2,480,795,409 miles** on both sides.
- Cancelled flights in the sample: **51,610**, all with NULL delay measures.
- Flights carrying `dep_delay_min`: **2,880,977**.
- Flights carrying `arr_delay_min`: **2,871,191**.

### 8.3 Status and sampling sanity checks

```sql
SELECT s.flight_status, count(*) AS flights
FROM project_dw.fact_flight f
JOIN project_dw.dim_flight_status s ON s.status_key = f.status_key
GROUP BY s.flight_status
ORDER BY flights DESC;
```

Expected sample distribution:

| Status | Flights |
|---|---:|
| ON_TIME | 2,216,997 |
| DELAYED | 655,195 |
| CANCELLED | 51,610 |
| DIVERTED | 8,785 |

```sql
SELECT count(*) AS cancelled_with_delay
FROM project_dw.fact_flight
WHERE is_cancelled
  AND (dep_delay_min IS NOT NULL OR arr_delay_min IS NOT NULL);
```

Expected: **0**.

### 8.4 Weather view smoke test

```sql
SELECT count(*) AS rows,
       count(*) FILTER (WHERE iata_code IS NULL OR iata_code = '') AS bad_keys
FROM project_reporting.vw_weather_delay;
```

Expected: **123,355 rows, 0 bad keys** for the standard build. Weather is 2025-only and ends 2025-08-27.

---

## 9. Running a bigger sample

The standard build samples `raw_id % 4 = 0` (25%). The original reason was local disk exhaustion during the full 11.7 M-row join, not a modelling requirement.

To build **50%**:

1. In `Phase2/07_fact_loads.sql`, change both occurrences of `s.raw_id % 4 = 0` to `s.raw_id % 2 = 0`.
2. In `Phase2/09_data_quality_checks.sql`, change both occurrences of `raw_id % 4 = 0` to `raw_id % 2 = 0` in the reconciliation checks.
3. Rerun `05` → `09` with `--batch-id 1`.
4. Update every report/Markdown figure that quotes row counts, because they will roughly double.

To build **100%**, remove the `% 4 = 0` predicates entirely (or use `1 = 1`) in the same four places.

Expected scale:

| Sample | `fact_flight` | `fact_aircraft_route` | Live DB size (approx.) |
|---|---:|---:|---:|
| 25% (standard) | 2,932,587 | 2,912,318 | 6.4 GB |
| 50% | ~5.87 M | ~5.8 M | ~12 GB |
| 100% | 11,730,351 | ~11.6 M | 25–35 GB + baseline copy |

For a full load, skip `Phase2/08_performance_baseline.sql` unless you need the indexing experiment, and allow **60–80 GB free**. The `08` plain copy duplicates the flight fact.

All Phase 3 SQL works unchanged at a larger sample; only the numbers in the Markdown reports change. Re-run the queries before quoting any figure.

**Do not mix sample sizes.** A 50% `fact_flight` with 25% `fact_aircraft_route` is internally inconsistent. Change both facts together.

---

## 10. Re-running and monthly refresh

### 10.1 Is it idempotent?

Yes for a full reload with the same batch ID:

- `05` truncates raw staging with `RESTART IDENTITY` before `\copy`.
- `06`/`07` delete the current batch's rows before inserting.
- Dimensions use Type 1 upserts.
- The deterministic sample selects the same `raw_id` values as long as the CSV row order is stable.
- `09` truncates and rewrites `dq_check_result`.

A second `05` → `09` run with `--batch-id 1` should reproduce the same counts. That is the intended cron behaviour.

### 10.2 Batch IDs

`05_staging_loads.sql` hardcodes `batch_id = 1`. The safe options are:

- **Full refresh:** always use `--batch-id 1`; this is the recommended cron behaviour.
- **New batch:** pass a new `--batch-id`, then also edit the `VALUES (1, ...)` in `05_staging_loads.sql` to match. If you skip the edit, `07` looks for batch 1 and loads nothing.

A future improvement would be to parameterize the batch ID in `05` and pass it through from the wrapper, but the current repo does not do that.

### 10.3 Recommended refresh cadence

| Source | Cadence | Notes |
|---|---|---|
| BTS On-Time | Monthly | New month appears with ~3-month lag |
| BTS T-100 | Monthly / manual | Still manual; refresh the two zips when a new month appears |
| NOAA | No refresh | 2025-only in the current bucket; no 2026 prefix |
| FAA | Quarterly / ad hoc | Current snapshot only; re-downloading changes aircraft attributes |
| DB1B | Not used | Safe to omit |

A **monthly full reload** is simpler and safer than trying to append one month, because the dimensions and the deterministic sample are designed around a full snapshot. Run it after BTS publishes, for example on the 15th at 02:00.

### 10.4 If you only need evaluation

Use the dump in **§6**. Rebuilding is for reproducibility checks, not for the presentation itself.

---

## 11. Deployment options

The pipeline is a batch job: download → prep CSVs → psql loads → DQ. It does not need a web server. Pick the simplest option that matches where the data will live.

### 11.1 Recommended: always-on Linux VM + cron/systemd

Best for a scheduled monthly refresh and for handover. A small Ubuntu VM with 2 vCPU / 8 GB RAM / 80 GB SSD is enough for the 25% build.

Wrapper `/opt/dwbi/run_pipeline.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

REPO=/opt/dwbi/DWBI-Project
LOG=/var/log/dwbi
mkdir -p "$LOG"
cd "$REPO"

export PGHOST=localhost
export PGPORT=5432
export PGUSER=dwbi_loader
export PGDATABASE=aviation_dw
export PGPASSFILE=/home/dwbi/.pgpass

# One run at a time.
exec 9>/tmp/dwbi.lock
flock -n 9 || { echo "another run is active"; exit 1; }

echo "=== $(date -Is) download ==="
python3 Phase1/02_Data_Pack/scripts/03_download_all_years.py all

echo "=== $(date -Is) prep ==="
python3 Phase2/etl_python/05_prepare_staging.py --batch-id 1

echo "=== $(date -Is) load ==="
for f in 05_staging_loads 06_dimension_loads 07_fact_loads 08_performance_baseline 09_data_quality_checks; do
  echo "--- $f"
  psql -X -v ON_ERROR_STOP=1 -f "Phase2/$f.sql"
done

echo "=== $(date -Is) views ==="
psql -X -v ON_ERROR_STOP=1 -f Phase3/03_reporting_views.sql
psql -X -v ON_ERROR_STOP=1 -f Phase3/04_factor_analysis_views.sql
```

`crontab -e`:

```cron
# Monthly, 15th at 02:15. Adjust to the BTS publication calendar.
15 2 15 * * /usr/bin/flock -n /tmp/dwbi.lock /opt/dwbi/run_pipeline.sh >> /var/log/dwbi/run.log 2>&1
```

A systemd timer is preferable if you want journald logs, failure units and `OnCalendar=`:

```ini
# /etc/systemd/system/dwbi.service
[Unit]
Description=DWBI aviation warehouse refresh
After=network-online.target postgresql.service

[Service]
Type=oneshot
User=dwbi
WorkingDirectory=/opt/dwbi/DWBI-Project
ExecStart=/opt/dwbi/run_pipeline.sh
```

```ini
# /etc/systemd/system/dwbi.timer
[Unit]
Description=Monthly DWBI refresh

[Timer]
OnCalendar=*-*-15 02:15:00
Persistent=true

[Install]
WantedBy=timers.target
```

Enable with `systemctl enable --now dwbi.timer`.

### 11.2 Windows Task Scheduler

Use this if the teammate's evaluation machine is Windows and stays on.

1. Create `run_pipeline.ps1` with `$ErrorActionPreference = 'Stop'`.
2. Set `$env:PGPASSWORD`, `Set-Location` to the repo, and call `python` and the full `psql.exe` path for each file.
3. Check `$LASTEXITCODE` after every call and `exit` non-zero on failure.
4. Create a task: **Monthly**, 15th, 02:15, “Run whether user is logged on or not”, “Start in” = repo root.
5. Send the output to a dated log file and enable “History” so a failed run is visible.

PowerShell shape:

```powershell
$ErrorActionPreference = 'Stop'
$repo = 'C:\DWBI\DWBI-Project'
$psql = 'C:\Program Files\PostgreSQL\18\bin\psql.exe'
$env:PGPASSWORD = '...'
Set-Location $repo

python Phase1/02_Data_Pack/scripts/03_download_all_years.py all
if ($LASTEXITCODE) { throw 'download failed' }

python Phase2/etl_python/05_prepare_staging.py --batch-id 1
if ($LASTEXITCODE) { throw 'prep failed' }

foreach ($f in '05_staging_loads','06_dimension_loads','07_fact_loads','08_performance_baseline','09_data_quality_checks') {
    & $psql -X -v ON_ERROR_STOP=1 -U postgres -d aviation_dw -f "Phase2/$f.sql"
    if ($LASTEXITCODE) { throw "load failed: $f" }
}
```

The native `psql` output is noisy; redirect it to a log and check the exit code rather than parsing stdout.

### 11.3 Docker Compose

Useful for a reproducible demo, not required for the course. Sketch:

```yaml
services:
  db:
    image: postgres:18
    environment:
      POSTGRES_PASSWORD: change-me
    ports:
      - "5432:5432"
    volumes:
      - pgdata:/var/lib/postgresql/data

  loader:
    image: python:3.12-slim
    working_dir: /work
    volumes:
      - .:/work
    depends_on:
      - db
    environment:
      PGHOST: db
      PGUSER: postgres
      PGPASSWORD: change-me
    command: >
      bash -lc "apt-get update && apt-get install -y postgresql-client &&
      pip install -r Phase1/02_Data_Pack/requirements.txt &&
      python Phase1/02_Data_Pack/scripts/03_download_all_years.py all &&
      python Phase2/etl_python/05_prepare_staging.py --batch-id 1 &&
      psql -v ON_ERROR_STOP=1 -d postgres -f Phase2/00_create_database.sql &&
      psql -v ON_ERROR_STOP=1 -d aviation_dw -f Phase2/01_create_schemas.sql"

volumes:
  pgdata:
```

This sketch is a starting point, not a tested compose file. The important points are: mount the repo so `\copy` can see the CSVs, install `postgresql-client`, and wait for PostgreSQL to accept connections before running `00`.

### 11.4 Managed PostgreSQL + external scheduler

You can put `aviation_dw` on a managed service (RDS, Azure Database, Neon, Supabase), but:

- `\copy` is client-side, so the loader still needs the raw/cleaned files and a psql client.
- 11.7 M-row loads and 6+ GB databases may exceed free tiers.
- Network transfer and storage costs matter.
- Restrict the public dashboard role to `SELECT` on `project_reporting` only.

For this course, a local VM is simpler and cheaper than a managed service.

### 11.5 Power BI refresh

The `.pbip` project is a separate artefact, not part of the cron job. If you publish to Power BI Service:

- Use **Import** mode with the Gold views.
- Install a gateway only if the database is on-premises.
- Schedule refresh **after** the warehouse job finishes, not at the same time.
- Keep the `Jan–Aug` YoY guard; a refresh must not make full-year 2026 look comparable to full-year 2025.
- If you cannot use a gateway, refresh manually before the presentation and keep the `.pbip` local.

### 11.6 Option comparison

| Option | Best for | Pros | Cons |
|---|---|---|---|
| Local PostgreSQL + manual run | Evaluation, one-off rebuild | Simplest, no cloud | Laptop must be on; no schedule |
| Linux VM + cron/systemd | Recurring refresh, teammate handover | Cheap, predictable, logs | Needs a VM and Linux basics |
| Windows Task Scheduler | Windows-only lab machine | No new OS | Fragile paths, password in task |
| Docker Compose | Reproducible demo | Same environment everywhere | Image/volume setup, heavier |
| Managed Postgres | Remote access | Backups, availability | Cost, transfer, `\copy` still external |

**Recommendation:** standard build on a laptop for evaluation; Linux VM + cron if the project must refresh itself. Keep the dump as the emergency path.

---

## 12. Monitoring, logs and failure recovery

The warehouse already records its own audit:

| Object | What it tells you |
|---|---|
| `project_staging.etl_batch` | Batch ID, status, notes, timestamps |
| `project_staging.etl_run_log` | Per-step rows inserted, status, finish time |
| `project_staging.stg_rejected_rows` | Rejected rows with reason |
| `project_staging.dq_check_result` | Latest 30 checks, with observed/expected/passed |

Useful queries:

```sql
-- Latest ETL runs
SELECT batch_id, step_name, target_table, rows_inserted, status, finished_at
FROM project_staging.etl_run_log
ORDER BY run_id DESC
LIMIT 20;

-- Latest batch status
SELECT * FROM project_staging.etl_batch ORDER BY batch_id DESC LIMIT 5;

-- Rejected rows
SELECT reason, count(*) FROM project_staging.stg_rejected_rows GROUP BY reason;

-- DQ failures
SELECT check_name, severity, observed, expected, notes
FROM project_staging.dq_check_result
WHERE NOT passed;
```

Failure policy for a scheduled job:

1. Stop on the first non-zero exit (`ON_ERROR_STOP=1`, `set -e`).
2. Log the date, step and full psql stderr.
3. Do **not** automatically retry a failed load; a partial load can leave mixed batches. Inspect, fix, then rerun `05` → `09` with batch 1.
4. Alert by email, Slack webhook, or `ntfy` after a failure.
5. Keep the previous dump until the new run passes DQ.

A simple alert line:

```bash
curl -fsS -d "DWBI refresh failed on $(hostname) at $(date -Is)" https://ntfy.sh/your-topic
```

Do not put secrets in the alert URL.

---

## 13. Security and secrets

- Never commit `PGPASSWORD`, `.pgpass`, dumps, Power BI credentials, or raw data.
- `.gitignore` already excludes `raw_data/*`, `cleaned_data/*`, venvs and Python caches.
- On Linux, `chmod 600 ~/.pgpass`; format is `host:port:database:user:password`.
- On Windows, scope the scheduled task to a dedicated user; avoid putting the password in the task action if possible.
- Create a read-only reporting role:

```sql
CREATE ROLE dwbi_reader LOGIN PASSWORD '...';
GRANT CONNECT ON DATABASE aviation_dw TO dwbi_reader;
GRANT USAGE ON SCHEMA project_reporting TO dwbi_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA project_reporting TO dwbi_reader;
ALTER DEFAULT PRIVILEGES IN SCHEMA project_reporting
  GRANT SELECT ON TABLES TO dwbi_reader;
```

- Grant the loader role ownership of `project_staging`, `project_dw` and `project_reporting`, or run as the owner.
- Do not expose PostgreSQL port 5432 to the public internet. Use a firewall/VPN.

---

## 14. Deliverables: in the repo vs still to generate

The Phase 3 handout lists 8 deliverables. The SQL, Markdown sources, generated PDFs, final PPTX and the Power BI Project are all in the repo. The only artefact still to assemble is a single dashboard-screenshots PDF from the three committed PNGs.

| # | Deliverable | Format | Status | Source / how to produce |
|---:|---|---|---|---|
| 1 | Analytical SQL Queries | SQL | **In repo** | `Phase3/01_analytical_queries.sql` |
| 2 | OLAP Queries | SQL | **In repo** | `Phase3/02_olap_queries.sql` |
| 3 | Reporting Views | SQL | **In repo** | `Phase3/03_reporting_views.sql`, `04_factor_analysis_views.sql` |
| 4 | Indexing Report | PDF | **PDF in repo** | `Phase3/Reports/Indexing_Performance_Report.pdf`; source `Phase3/Docs/Indexing_Performance_Report.md` |
| 5 | Power BI Dashboard | PBIX | **Project in repo** | Open `Phase3/PowerBI_Dashboard/PowerBI/Aviation.pbip`; spec `Phase3/Docs/Dashboard_Specification.md` |
| 6 | Dashboard Screenshots | PDF | **PNGs in repo; PDF pending** | `Phase3/PowerBI_Dashboard/Screenshots/page{1,2,3}_*.png`; combine into one PDF |
| 7 | Business Insights Report | PDF | **PDF in repo** | `Phase3/Reports/Business_Insights_Report.pdf`; source `Phase3/Docs/Business_Insights_Report.md` |
| 8 | Final Presentation | PPT | **In repo** | `Phase3/Presentation/Aviation_Reliability_and_Performance_Final_Presentation.pptx`; outline `Phase3/Docs/Final_Presentation_Outline.md` |

Additional artefacts already in the repo:

- `Phase2/Data_Cleaning_Report.pdf` and `Phase2/Data_Quality_Report.pdf`.
- `Phase3/Reports/Delay_Factor_Insights.pdf` and `Phase3/Reports/Passenger_Impact_Insights.pdf` — evidence PDFs for the insight reports.
- `Phase3/Presentation/Presentation_Prep_Guide.pdf` — speaker-prep companion to the deck.
- `Phase3/Reports/Phase3_Evaluation_Prep.pdf` and `Phase3/Docs/PHASE3_EVALUATION_PREP.md` — Phase 3 evaluation Q&A, marks map and numbers to know.
- `Phase3/PowerBI_Dashboard/` — `.pbip` project, TMDL semantic model, PBIR report pages, three screenshots and the `gen_pbip.py` generator.
- `Phase3/Docs/Delay_Factor_Insights.md` — factor analysis evidence.
- `Phase3/Docs/Passenger_Impact_Insights.md` — passenger/consequence evidence.
- `Phase3/Docs/Dashboard_Specification.md` — dashboard build spec.
- `Phase3/Docs/Final_Presentation_Outline.md` — slide-by-slide outline.
- `PHASE2_EVALUATION_PREP.md` — evaluation Q&A and verified numbers.

### 14.1 What must be refreshed if data changes

If you rebuild with a different sample or a newer BTS/FAA snapshot, these documents contain hard-coded figures and must be re-checked:

- `Phase3/Docs/Indexing_Performance_Report.md` (timings and counts)
- `Phase3/Docs/Delay_Factor_Insights.md` (cause shares, weather averages)
- `Phase3/Docs/Passenger_Impact_Insights.md` (top routes, on-time percentages)
- `Phase3/Docs/Business_Insights_Report.md`
- `Phase3/Docs/Final_Presentation_Outline.md`
- `Phase3/Docs/PHASE3_EVALUATION_PREP.md`
- `Phase3/PowerBI_Dashboard/README.md` and the `.pbip` measures (headline numbers)
- `Phase2/DATA_QUALITY_REPORT.md` and `SUBMISSION_REPORT.md`
- The dashboard captions and the PPT

The SQL does not need to change; the numbers do.

### 14.2 Suggested evaluation run-through

1. Show the DQ scorecard: **30/30, 0 warnings, 0 failures**.
2. Show `fact_flight` = 2,932,587 and explain the 25% sample.
3. Run one analytical query, one ROLLUP/CUBE query, and one Gold-view query.
4. Show the indexing before/after table (6,612 ms → 246 ms baseline; warm run 404 → 133 ms).
5. Open the dashboard pages and the Business Insights PDF.
6. Close with the three decisions and the limitations.

---

## 15. Known limitations and caveats

- **Flight facts are a 25% sample.** Never present raw flight counts as full volumes. Rates, shares and averages are valid estimates; totals are not.
- **2026 ends in August.** Year-over-year comparisons must use **January–August on both sides**. Never compare full-year 2025 with partial-year 2026.
- **Weather is 2025-only** and ends 2025-08-27. There is no 2026 weather and no weather YoY.
- **No fare data, no customer entity.** Revenue = passengers/seats; Customers = routes/airports. Do not claim monetary loss or customer churn.
- **Aircraft attributes are one FAA snapshot.** `dim_aircraft` has Type 2 scaffolding (`is_current`, effective/expiry dates) but no history rows, because the source is a single snapshot.
- **Unknown members are real audit rows.** `-1` and `UNK-UNK` are filtered inside Gold views, not deleted from the warehouse.
- **DB1B is downloaded but unused.** It is not part of any fact.
- **The `05`/`07` syntax refactor has not been re-run as a full live load.** The latest verified figures come from the pre-refactor load; the refactored scripts were validated by `PREPARE` only. A fresh clone rebuild is the definitive acceptance test. If counts differ, compare against §8 before assuming the refactor is wrong.
- **No materialized views have been created yet.** The indexing report notes timed `REFRESH MATERIALIZED VIEW` as future work.
- **FAA/BTS drift.** Re-downloading later can change counts; DQ is the gate, not exact historical bytes.
- **`Sample SQLS/` is not ours.** Do not edit or execute it.

---

## 16. Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `psql: error: connection ... password authentication failed` | Wrong user/password; Windows default user | Use `-U postgres`, set `PGPASSWORD`, or create `.pgpass` |
| `psql` not found | PostgreSQL `bin` not on PATH | Use `C:\Program Files\PostgreSQL\18\bin\psql.exe` or add to PATH |
| `\copy: No such file or directory` | Not running from repo root; CSVs not generated | `cd` to repo root; run the Python prep step |
| `relation "project_dw..." does not exist` | Ran scripts out of order or `01`/`03` failed | Start from `00` and check `ON_ERROR_STOP` |
| `database "aviation_dw" already exists` | Re-running `00` | Skip `00`; use `99` reset or drop the DB |
| `fact_flight` is 0 | Batch mismatch; `07` looked for batch 1 | Use `--batch-id 1`; check `etl_batch` |
| `fact_route_demand` is low/0 | T-100 missing or wrong class | Place both zips; keep `CLASS = 'F'` |
| DQ volume failure on weather | NOAA files missing/short | Re-run `noaa` download; check 30 files |
| Disk full during `07`/`08` | 25% sample too large for free space; baseline copy | Free space; skip `08`; use 25% sample |
| `08` fails because `project_perf` exists | Re-run is fine; it drops/recreates the table | Check permissions; no action normally |
| `Phase3/05` fails on `project_perf.fact_flight_plain` | `08` not run | Run `08` first, or skip `05` |
| Downloads return HTML | BTS/NOAA blocked or URL changed | Open the URL in a browser; check manifest; retry |
| NOAA 2026 files missing | No 2026 prefix exists | Expected; weather is 2025-only |
| T-100 download page rejects scripted requests | Form needs viewstate/session | Download manually per §3.3 |
| Encoding/garbled text | CSV/terminal encoding | Use UTF-8; `chcp 65001` on Windows if needed |
| `DROP DATABASE` says sessions active | Open connections | Use `WITH (FORCE)` in PostgreSQL 13+ |

For a failed load, the safest recovery is:

```bash
psql -U postgres -d aviation_dw -f Phase2/99_reset_database.sql
# then 01 → 09 again, with batch 1
```

Do not try to patch half-loaded facts by hand.

---

## 17. Teammate acceptance checklist

Before saying “I have it running”:

- [ ] Repo cloned; `git log -1` shows `39f9969` or later.
- [ ] Python venv active; `pip install -r Phase1/02_Data_Pack/requirements.txt` succeeded.
- [ ] Raw data present: 20 On-Time zips, 2 T-100 zips, 30 NOAA files, FAA MASTER/ACFTREF/DEREG.
- [ ] `DOWNLOAD_VERIFICATION.md` shows 2025 12 months and 2026 8 months.
- [ ] `aviation_dw` exists with three schemas.
- [ ] `05_prepare_staging.py --batch-id 1` produced 8 CSVs.
- [ ] `05` → `09` all exit 0 with `ON_ERROR_STOP=1`.
- [ ] `fact_flight` = 2,932,587; `fact_route_demand` = 232,281; `fact_airport_weather` = 171,047; `fact_aircraft_route` = 2,912,318.
- [ ] DQ = 30 checks, 30 passed, 0 warnings, 0 failures; 19 orphan checks all zero.
- [ ] Cancelled flights = 51,610 and none carry delay minutes.
- [ ] `Phase3/03` and `04` created the 9 views.
- [ ] `Phase3/01` and `02` run without error.
- [ ] `Phase3/05` either runs successfully or is deliberately skipped (no `08`).
- [ ] Dashboard `.pbip` opens and the three pages render (screenshots in `Phase3/PowerBI_Dashboard/Screenshots/`).
- [ ] Indexing PDF, Business Insights PDF, screenshots PDF and PPT exist.
- [ ] You can explain the 25% sample, the 2025-only weather and the Jan–Aug YoY rule without reading notes.

---

## 18. Where to read more

| File | Use it for |
|---|---|
| `README.md` | Project overview, architecture, quick start |
| `PROJECT_CONTEXT.md` | Source decisions, grain rules, caveats |
| `SUBMISSION_REPORT.md` | Phase 2 load and validation summary |
| `reference.md` | Phase 1 intent → Phase 2 results → Phase 3 handover |
| `PHASE2_EVALUATION_PREP.md` | Evaluation Q&A, marks map, numbers to know |
| `Phase2/README.md` | Phase 2 run order and batch rules |
| `Phase2/DATA_CLEANING_REPORT.md` | Cleaning rules and final-load figures |
| `Phase2/DATA_QUALITY_REPORT.md` | Authoritative 30/30 DQ results and performance baseline |
| `Phase3/Docs/Dashboard_Specification.md` | Power BI build spec and DAX |
| `Phase3/Docs/Final_Presentation_Outline.md` | 12-slide presentation plan |
| `Phase3/Docs/PHASE3_EVALUATION_PREP.md` | Phase 3 evaluation Q&A, marks map, numbers to know |
| `Phase1/02_Data_Pack/README.md` | Data pack contents and download notes |
| `Phase1/02_Data_Pack/DOWNLOAD_VERIFICATION.md` | Last verified download counts |
| `Planning/DWBI_Lab_Phase_3.md` | Phase 3 handout requirements |
| `Planning/Phase2_Gaps_and_Phase3_Plan.md` | Gap closure, B1–B4 specs, commit mapping |

---

**Bottom line for the teammate:** clone the repo, restore the dump if you have it, otherwise download the four sources and run `00 → 01 → 02 → 03 → 04 → Python → 05 → 06 → 07 → 08 → 09`, then `Phase3/03 → 04 → 01 → 02 → 05`. Gate on the counts in §8 and the 30/30 DQ result. If you change the sample, change both facts and both reconciliation predicates, and refresh every report that quotes a number.
