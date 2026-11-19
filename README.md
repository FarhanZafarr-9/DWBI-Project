# Aviation Reliability & Performance Data Warehouse

**DL3004 — Data Warehousing & Business Intelligence | Team: Null Pointers**

An end-to-end PostgreSQL warehouse that brings together US domestic flight operations,
passenger demand, airport weather and aircraft registry data so that operations and
commercial managers can see **where delays happen, what drives them, and how reliability
relates to passenger demand**.

- Team: Farhan (23L-2589), Haris Hassaan (23L-2642), Muhammad Zuraiz Anjum (23L-2547), Zoraiz Rizwan (23L-6008)
- Repository: <https://github.com/FarhanZafarr-9/DWBI-Project.git>
- Current status: **Phase 2 complete and validated; Phase 3 SQL and reports delivered** — dashboard/PDF/PPT artefacts are the remaining step.

---

## 1. The business question

Delays and cancellations cost airlines and airports money and customer trust, but the
evidence sits in separate source systems. This project integrates four sources into
one dimensional model so that the two halves of the question can be answered together:

| Half | Question | Where it lives |
|---|---|---|
| **What affects aviation** | Carrier, weather, NAS, security, late aircraft, congestion, aircraft age/model, schedule | Delay-cause measures, weather and aircraft facts, time/aircraft dimensions |
| **How it affects** | Departure/arrival delay, cancellations, passenger and route impact | Flight fact, status dimension, route-demand fact |

Four conformed dimensions — **Date, Airport, Airline, Route** — are the join points that
make the cross-process analysis possible.

---

## 2. Architecture

```mermaid
flowchart LR
    subgraph SRC["Source systems"]
        A["BTS On-Time<br/>2025 + 2026 M1-M8"]
        B["BTS T-100<br/>passenger demand"]
        C["NOAA ISD<br/>hourly weather"]
        D["FAA Registry<br/>aircraft master"]
        E["Airport seed<br/>+ US holidays"]
    end

    subgraph STG["project_staging"]
        F["stg_*_raw<br/>typed as received"]
        G["stg_*_clean<br/>validated + standardised"]
        H["etl_batch / etl_run_log<br/>stg_rejected_rows / dq_check_result"]
    end

    subgraph DW["project_dw"]
        I["8 conformed dimensions"]
        J["4 fact tables"]
    end

    subgraph REP["project_reporting"]
        K["Views and marts<br/>(Phase 3)"]
    end

    A --> F
    B --> F
    C --> F
    D --> F
    E --> F
    F --> G
    G --> I
    I --> J
    J --> K
    H -.->|audit + reject + DQ| G
    H -.->|audit + DQ| J
```

Sources land in `project_staging` exactly as received, are cleaned into `stg_*_clean`,
and only then feed `project_dw`. No cleaning happens inside the warehouse layer.
Every fact uses integer surrogate keys; natural keys remain as dimension attributes.

### Medallion mapping

| Layer | Project object |
|---|---|
| Bronze (raw) | `project_staging.stg_*_raw` |
| Quality gate / quarantine | `stg_rejected_rows`, `dq_check_result` |
| Silver (clean) | `project_staging.stg_*_clean` |
| Dimensional DW | `project_dw` — 8 dimensions, 4 facts |
| Gold (marts) | `project_reporting` — views and materialized views |
| Audit | `etl_batch`, `etl_run_log` |

---

## 3. Dimensional model

A constellation (galaxy) schema: **4 fact tables + 8 dimensions**. Each dimension has
a `-1` Unknown member so no fact row is ever orphaned.

```mermaid
erDiagram
    dim_date            ||--o{ fact_flight          : date_key
    dim_time            ||--o{ fact_flight          : sched_dep_time_key
    dim_airline         ||--o{ fact_flight          : airline_key
    dim_airport         ||--o{ fact_flight          : "origin / destination"
    dim_route           ||--o{ fact_flight          : route_key
    dim_aircraft        ||--o{ fact_flight          : aircraft_key
    dim_flight_status   ||--o{ fact_flight          : status_key

    dim_date            ||--o{ fact_route_demand    : date_key
    dim_airline         ||--o{ fact_route_demand    : airline_key
    dim_route           ||--o{ fact_route_demand    : route_key

    dim_date            ||--o{ fact_airport_weather : date_key
    dim_time            ||--o{ fact_airport_weather : time_key
    dim_airport         ||--o{ fact_airport_weather : airport_key
    dim_weather_condition ||--o{ fact_airport_weather : condition_key

    dim_date            ||--o{ fact_aircraft_route  : date_key
    dim_aircraft        ||--o{ fact_aircraft_route  : aircraft_key
    dim_route           ||--o{ fact_aircraft_route  : route_key
    dim_airline         ||--o{ fact_aircraft_route  : airline_key
```

| Fact | Grain | Measures |
|---|---|---|
| `fact_flight` | One scheduled flight leg, origin → destination, one date | Departure/arrival delay, 5 delay causes, taxi, air time, distance, cancelled/diverted |
| `fact_route_demand` | One airline on one route in one month | Passengers, seats, departures (load factor derived) |
| `fact_airport_weather` | One hourly observation at one airport | Temperature, visibility, wind, precipitation |
| `fact_aircraft_route` | One aircraft on one route on one date | None — factless, rows are counted |

---

## 4. Repository layout

```text
DWBI-Project/
├── README.md                    # this file
├── PROJECT_CONTEXT.md           # working context and source caveats
├── SUBMISSION_REPORT.md         # Phase 2 load + validation summary
├── reference.md                 # original intent vs Phase 2 results vs Phase 3 plan
├── Phase1/
│   ├── 01_Project_Documentation/  # proposal, requirements, 10 questions, grain, schema
│   └── 02_Data_Pack/              # reference CSVs + Python download/build/verify scripts
├── Phase2/
│   ├── etl_python/                # 05_prepare_staging.py (flat CSV builder)
│   ├── 00_create_database.sql
│   ├── 01_create_schemas.sql
│   ├── 02_staging_tables.sql
│   ├── 03_dw_tables.sql
│   ├── 04_seed_dimensions.sql
│   ├── 05_staging_loads.sql
│   ├── 06_dimension_loads.sql
│   ├── 07_fact_loads.sql
│   ├── 08_performance_baseline.sql
│   ├── 09_data_quality_checks.sql
│   ├── 99_reset_database.sql      # destructive: drops all project schemas
│   ├── DATA_CLEANING_REPORT.md / Data_Cleaning_Report.pdf
│   └── DATA_QUALITY_REPORT.md  / Data_Quality_Report.pdf
├── Phase3/
│   ├── 01_analytical_queries.sql
│   ├── 02_olap_queries.sql
│   ├── 03_reporting_views.sql
│   ├── 04_factor_analysis_views.sql
│   ├── 05_indexing_queries.sql
│   ├── Docs/                       # Markdown sources: insights, indexing report, dashboard spec, outline, evaluation prep
│   ├── Reports/                    # generated PDFs (Business Insights, Delay Factors, Indexing, Passenger Impact, Evaluation Prep)
│   ├── PowerBI_Dashboard/          # .pbip project, TMDL model, three report pages, screenshots
│   └── Presentation/               # final PPTX + presentation prep PDF
└── Planning/                      # gap checklists, plans, lab outlines
```

Large raw source files are gitignored; only scripts, reference CSVs, SQL and reports
are version-controlled.

---

## 5. Build and load

Requires PostgreSQL 18 and psql. All scripts are re-runnable.

```bash
pip install -r Phase1/02_Data_Pack/requirements.txt
python Phase2/etl_python/05_prepare_staging.py --batch-id 1
psql -d aviation_dw -f Phase2/05_staging_loads.sql
```

Full script order:

```mermaid
flowchart LR
    A["00 + 01<br/>database + schemas"] --> B["02 + 03<br/>staging + DW tables"]
    B --> C["04<br/>seed -1 members"]
    C --> D["Python Phase2/etl_python/05_prepare_staging.py<br/>flat raw CSVs"]
    D --> E["05_staging_loads.sql<br/>raw → clean"]
    E --> F["06_dimension_loads.sql"]
    F --> G["07_fact_loads.sql"]
    G --> H["08_performance_baseline.sql<br/>plain copy for indexing tests"]
    H --> I["09_data_quality_checks.sql"]
```

Filename order now matches run order: `05` loads staging, `06`/`07` load the DW,
`08` builds the plain baseline, and `09` runs the checks last. `99` is an optional
teardown script. See `Phase2/README.md` for details. Run `05_staging_loads.sql`
from the repo root; its `\copy` paths are relative.

### Restore the prebuilt dump (fast path)

If you only need the populated warehouse — for querying, demos or inspection — skip the
Python/ETL steps above and restore the prebuilt dump instead:

- Release: <https://github.com/FarhanZafarr-9/DWBI-Project/releases/tag/data-2026-12-03>
- Asset: `aviation_dw_2026-12-03.dump` — 688,864,945 bytes, `pg_dump -Fc -Z 6`, PostgreSQL 18.6
- SHA256: `8D43FEE3F43D9B80EA05FF6ABEFC317BF0074B70A89B702A3B4E435F2351B67E`

The archive already contains every schema (`project_staging`, `project_dw`,
`project_reporting`, `project_perf`), all raw and clean staging tables, all dimensions
and facts, every index and constraint, and the nine Phase 3 reporting views. No source
CSVs and no database credentials are required.

Download it with the browser or the GitHub CLI:

```bash
gh release download data-2026-12-03 --pattern "aviation_dw_2026-12-03.dump"
```

Restore into a **fresh, empty** database (the dump does not include `CREATE DATABASE`):

```bash
createdb -U postgres aviation_dw
pg_restore -U postgres -d aviation_dw --no-owner --no-privileges -j 4 aviation_dw_2026-12-03.dump
```

Notes:

- Use the **PostgreSQL 18** `pg_restore` (or newer). A custom-format archive cannot be
  read by an older `pg_restore`; the server itself may still be an older version.
- On Windows, call the binary by full path, e.g.
  `"C:\Program Files\PostgreSQL\18\bin\pg_restore.exe"`.
- `--no-owner --no-privileges` avoids role errors when your local superuser is not `postgres`.
- `-j 4` restores in parallel; lower it on a small machine.
- To list the archive contents without restoring:
  `pg_restore -l aviation_dw_2026-12-03.dump`.

Verify the restore:

```sql
-- 1. All four project schemas exist
SELECT schema_name
FROM information_schema.schemata
WHERE schema_name LIKE 'project\_%'
ORDER BY 1;
-- expect: project_dw, project_perf, project_reporting, project_staging

-- 2. Row counts must match the table in section 6
SELECT 'dim_airport' AS object, count(*) FROM project_dw.dim_airport
UNION ALL SELECT 'dim_route',         count(*) FROM project_dw.dim_route
UNION ALL SELECT 'fact_flight',       count(*) FROM project_dw.fact_flight
UNION ALL SELECT 'fact_route_demand', count(*) FROM project_dw.fact_route_demand
UNION ALL SELECT 'stg_flight_clean',  count(*) FROM project_staging.stg_flight_clean
ORDER BY object;

-- 3. Indexes, views and data-quality results were restored too
SELECT count(*) AS indexes FROM pg_indexes WHERE schemaname LIKE 'project\_%';
SELECT count(*) AS reporting_views
FROM information_schema.views
WHERE table_schema = 'project_reporting';
SELECT count(*) FILTER (WHERE passed) AS passed, count(*) AS total
FROM project_staging.dq_check_result;
```

A healthy restore returns the same counts as section 6 (`fact_flight` = **2,932,587**,
`stg_flight_clean` = **11,730,351**), 9 reporting views, all four schemas, and
**30 / 30** passing DQ checks, with no errors from `pg_restore`.

---

## 6. What is loaded

Validated on an isolated PostgreSQL 18 instance. Coverage: **2025-01 to 2026-08 (20 months)**.

| Layer | Table | Rows |
|---|---|---:|
| Clean | `stg_flight_clean` | 11,730,351 |
| Clean | `stg_route_demand_clean` | 601,435 |
| Clean | `stg_weather_clean` | 264,364 |
| Clean | `stg_aircraft_clean` | 319,417 |
| DW | `dim_date` / `dim_time` / `dim_airline` / `dim_airport` | 731 / 25 / 15 / 2,036 |
| DW | `dim_route` / `dim_aircraft` / `dim_flight_status` / `dim_weather_condition` | 7,345 / 319,418 / 5 / 3 |
| DW | `fact_flight` *(25% sample)* | 2,932,587 |
| DW | `fact_route_demand` | 232,281 |
| DW | `fact_airport_weather` | 171,047 |
| DW | `fact_aircraft_route` *(25% sample)* | 2,912,318 |

Clean staging, route demand, weather and all dimensions are **full loads**. The two
large flight-based facts use a deterministic systematic **25% sample**
(`raw_id % 4 = 0`, no `LIMIT`) because the full 11.7 M-row join exhausted local disk.
The sample covers all 20 published months. Weather observations are converted to
airport local time in ETL (`stg_weather_clean.observation_local`); local dates outside
`dim_date` (2024-12-31 boundary) are excluded from `fact_airport_weather`.

### Data quality

**Final run: 30 checks — 30 passed, 0 warnings, 0 failures.** All 19 referential-integrity
checks returned 0 orphan rows. The flight reconciliation check compares `fact_flight`
against the expected 25% sample of clean staging (`raw_id % 4 = 0`) and logs INFO:
2,932,587 observed vs 2,932,587 expected. Distance reconciliation also matches
(2,480,795,409 miles on both sides).
Anomaly found and fixed: 2,880,977 of 2,932,587 sampled flights carry a departure
delay; all 51,610 cancelled flights keep their `CANCELLED` status with delay columns
set to `NULL`.

```sql
SELECT check_name, severity, observed, expected, passed
FROM project_staging.dq_check_result
ORDER BY passed, check_name;
```

---

## 7. Known limitations

- 2026 On-Time and T-100 end in August — compare like-for-like M1–M8 only.
- NOAA weather ends 2025-08-27 and is UTC-hour grain; no 2026 weather and no weather YoY.
- DB1B covers 2025 Q1–Q2 only; fare analysis was out of scope.
- 102,821 facts use the `-1` Unknown member; `UNK-UNK` (261 T-100 rows, 14.8 M passengers)
  is the Unknown route, not a real route — it is filtered inside every Gold view.
- FAA is a single current registry snapshot; historical aircraft attributes are approximate.
- `project_reporting` holds the Phase 3 views; the built dashboard is a Power BI Project (`.pbip`) under `Phase3/PowerBI_Dashboard/`, with all three pages screenshotted.

---

## 8. Phase 3 status

The Phase 2 gaps above were inputs to Phase 3, not failures. Delivered as SQL, Markdown, generated PDFs, a deck and a Power BI Project:

- `01_analytical_queries.sql` — 12 queries answering the 10 business questions
- `02_olap_queries.sql` — labelled ROLLUP and CUBE
- `03_reporting_views.sql` / `04_factor_analysis_views.sql` — Gold views
- `05_indexing_queries.sql` + `Docs/Indexing_Performance_Report.md` — join/index/partition evidence
- `Docs/Delay_Factor_Insights.md` / `Docs/Passenger_Impact_Insights.md` — factor → passenger story
- `Docs/Dashboard_Specification.md` / `Docs/Final_Presentation_Outline.md` — build specs
- `Docs/PHASE3_EVALUATION_PREP.md` — evaluation Q&A, marks map and numbers to know
- `PowerBI_Dashboard/` — Power BI Project (`.pbip`), TMDL semantic model, three PBIR pages, screenshots and generator script

All three dashboard pages have been built and screenshotted; the repo now holds the SQL, Markdown, PDFs, PPTX and Power BI Project.

The flow from warehouse to decision:

```mermaid
flowchart LR
    Q["Q1–Q10<br/>business questions"]
    A["01_analytical_queries.sql<br/>12 analytical queries"]
    O["02_olap_queries.sql<br/>ROLLUP + CUBE"]
    D[("project_dw<br/>4 facts · 8 dimensions")]
    V["project_reporting<br/>9 Gold views"]
    B["Power BI<br/>Import model"]
    P1["Page 1<br/>Executive Overview"]
    P2["Page 2<br/>Detailed Analysis"]
    P3["Page 3<br/>Decision"]
    X["05_indexing_queries.sql<br/>indexes · partitions · EXPLAIN"]

    Q --> A --> D
    Q --> O --> D
    D --> V --> B
    X -.->|tunes| D
    B --> P1
    B --> P2
    B --> P3
```

All Phase 3 artefacts are in the repo: generated PDFs in `Phase3/Reports/`, the Power BI Project and dashboard screenshots in `Phase3/PowerBI_Dashboard/`, and the deck in `Phase3/Presentation/`.
See `reference.md` for the full Phase 1 intent → Phase 2 delivery → Phase 3 handover mapping.

---

## 9. Team collaboration & contributions

All team members contributed collaboratively across the entire data warehouse lifecycle, participating in architecture reviews, ETL implementation, and testing. Key collaborative focus areas included:

| Member | Roll Number | Primary Focus Areas |
|---|---|---|
| **Farhan** | 23L-2589 | Dimensional modeling, table partitioning, overall quality validation, project runbook & delay-factor reporting |
| **Haris Hassaan** | 23L-2642 | Pipeline run-order refactoring, fact load optimization, reporting views, dashboard specification & Phase 3 docs |
| **Muhammad Zuraiz Anjum** | 23L-2547 | Staging transformations & cleaning logic, OLAP queries, factor-analysis views & passenger-impact insights |
| **Zoraiz Rizwan** | 23L-6008 | Systematic sampling, ETL audit logging & re-run safety, indexing/performance benchmarks, Power BI dashboard & presentation |

> *Note: Core schemas, fact/dimension loads, data quality checks, analytical views, and Phase 3 deliverables were developed iteratively with peer review, ensuring all members share an understanding of the end-to-end pipeline.*
