# Phase 2 Gap Closure Checklist

**DL3004 Final Project | Team: Null Pointers**
**Source:** `Planning/Phase2_Gaps_and_Phase3_Plan.md` (G1–G10) + additional gaps found in project review (X1–X6)
**Last updated:** 2026-11-27

> **Overall definition of done:** a fresh database loads by running scripts in plain numeric order; DQ shows 30/30 pass with INFO rows documented rather than warnings; no absolute paths remain in tracked scripts; reporting views exclude Unknown members; YoY compares Jan–Aug only; and every Phase 3 deliverable still answers the core question — *which factors drive delays, and what does that cost?*

## Status key

| Mark | Meaning |
|---|---|
| `[ ]` | Not started |
| `[~]` | In progress |
| `[x]` | Done **and** verified — add date + evidence in the note |

Owner column is intentionally blank — assign names before starting.

---

## 0. Summary

| ID | Gap | Priority | Owner | Status |
|---|---|---|---|---|
| G1 | `fact_flight` and `fact_aircraft_route` are sampled (now 25%) | High | | `[x]` |
| G2 | Reconciliation check warns because of the sample | High | | `[~]` |
| G3 | No un-indexed / non-partitioned performance baseline | High | | `[x]` |
| G4 | DQ script numbered `05` but must run last | Medium | | `[~]` |
| G5 | Python ETL lives under `Phase1/`, not `Phase2/` | Medium | | `[x]` |
| G6 | Hardcoded CSV path in staging load script | Medium | | `[x]` |
| G7 | `-1` / `UNK-UNK` members pollute rankings | Medium | | `[ ]` |
| G8 | Medallion naming not stated (Bronze/Silver/Gold) | Medium | | `[~]` |
| G9 | Hierarchies for ROLLUP / DAX not verified | Medium | | `[ ]` |
| G10 | No revenue/customer measure — KPI mapping needed | Decision | | `[x]` |
| X1 | Weather → delay join not built (UTC vs local, 2025 only) | High | | `[~]` |
| X2 | Delay-cause share not analysed; cancelled NULL denominator | High | | `[ ]` |
| X3 | Congestion counts from 25% sample understate volume ~4× | Medium | | `[ ]` |
| X4 | Script numbering still wrong for staging vs dims/facts | High | | `[~]` |
| X5 | Documentation drift from submitted Phase 1 scope | Medium | | `[~]` |
| X6 | Audit trail / re-run gaps (`06`, `07`, `05`) | Low | | `[ ]` |

---

# Part A — Gaps from the Phase 3 plan

## G1. Sampled fact tables — now 25%, not 1-in-25

- [x] Decide and record: **25% documented sample** (D1).
- [ ] If full load: insert 20 monthly batches into the existing partitions, `COMMIT` + `VACUUM` between batches. *(Not applicable to D1.)*
- [x] Sample raised to 25%: `raw_id % 4 = 0` (2,932,587 rows) in `07_fact_loads.sql` (D1).
- [x] Applied the same decision to `fact_aircraft_route` (2,912,318 rows).
- [x] Recorded final row counts in `README.md`, `SUBMISSION_REPORT.md` and `PHASE2_EVALUATION_PREP.md` after the live reload.

**Acceptance**

```sql
SELECT COUNT(*) AS fact_flight_rows FROM project_dw.fact_flight;
SELECT COUNT(*) AS clean_flight_rows FROM project_staging.stg_flight_clean;
```

Counts match the documented decision (full = 11,730,351, or the stated sample). G2 passes without a warning.

**Note:** rates and averages survive sampling; raw counts and sums do not. State this in every chart caption.

---

## G2. Reconciliation warning

- [x] Changed the check to compare against the expected 25% sample (`raw_id % 4 = 0`) and set severity to INFO.
- [x] Added a distance reconciliation check: sum of `distance_miles`, fact vs the same 25% staging sample.
- [x] Added `active flights missing dep_delay` so the cancelled-flight rule cannot pass vacuously when every measure is NULL.
- [x] Fixed the flight numeric transform in `05_staging_loads.sql`: BTS exports `-3.00` / `23.00`, which the old integer-only regex discarded.
- [ ] Confirm live DQ results after the reload.

**Acceptance**

```sql
SELECT check_name, severity, observed, expected, passed
FROM project_staging.dq_check_result
ORDER BY passed, check_name;
```

**Final run: 30/30 pass, 0 WARN, 0 FAIL.** Flight reconciliation 2,932,587 vs
2,932,587 (INFO), distance reconciliation 2,480,795,409 vs 2,480,795,409 (PASS),
active flights missing `dep_delay` = 0, and unknown-member usage = 102,821 (INFO).

---

## G3. Performance baseline

- [x] Created `project_perf` schema in `Phase2/08_performance_baseline.sql`.
- [x] Created `project_perf.fact_flight_plain AS SELECT * FROM project_dw.fact_flight`.
- [x] Ran `ANALYZE project_perf.fact_flight_plain` in the script.
- [x] Kept the copy out of DQ and FK checks (only `project_*` DW tables are checked).

**Acceptance**

```sql
SELECT (SELECT COUNT(*) FROM project_perf.fact_flight_plain) AS plain,
       (SELECT COUNT(*) FROM project_dw.fact_flight) AS partitioned;
```

Both counts equal. Baseline is used for every "before" `EXPLAIN ANALYZE`.

---

## G4. DQ script number

- [x] Renamed `Phase2/05_data_quality_checks.sql` → `Phase2/09_data_quality_checks.sql` (D3).
- [x] Coordinated with **X4** — full renumber completed (D3).
- [x] Updated run-order references in: `README.md`, `Phase2/README.md`, `PROJECT_CONTEXT.md`, `SUBMISSION_REPORT.md`, `PHASE2_EVALUATION_PREP.md`, both PDF reports.

**Acceptance:** a fresh run in filename order completes without hitting DQ before data exists.

---

## G5. ETL script location

- [x] Moved `Phase1/02_Data_Pack/scripts/05_prepare_staging.py` → `Phase2/etl_python/`.
- [x] Left download/build scripts (`00`–`04`) under `Phase1/02_Data_Pack/scripts/`.
- [x] Updated commands in `README.md`, `PROJECT_CONTEXT.md`, `Phase2/README.md`, `PHASE2_EVALUATION_PREP.md`, `Phase2/05_staging_loads.sql` and `Phase2/DATA_CLEANING_REPORT.md`.
- [x] Rebased the script's data paths on the repo root so it still reads `Phase1/02_Data_Pack/data`.

**Acceptance:** the documented Python command works from the repo root.

---

## G6. Hardcoded CSV path

- [x] Replaced the absolute CSV path in `05_staging_loads.sql` with a repo-relative path:

  ```sql
  \copy project_staging.stg_flight_raw FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_flight_raw.csv WITH (FORMAT csv, HEADER true)
  ```

- [x] Documented `psql -d aviation_dw -f Phase2/05_staging_loads.sql` from the repo root.
- [x] Grepped scripts for absolute paths — no hits.
- [x] Live run proved psql does **not** substitute variables inside `\copy` arguments (both `:'data_dir'/...` and `:data_dir/...` failed), so the portable solution is a relative literal path, not a psql variable.

**Acceptance**

```powershell
git grep -n -F 'C:\Projects' -- '*.sql'
git grep -n -F '/home/' -- '*.sql'
```

No hits.

---

## G7. Unknown members in analytics

- [x] `Phase3/03_reporting_views.sql` filters `route_key <> -1` and both `airport_key <> -1` inside all five Gold views.
- [x] `UNK-UNK` is excluded from `vw_route_demand_ranking` and `vw_route_reliability`.
- [x] Smoke-test queries added to the same file; live run returned 0 rows for `UNK-UNK` and `-1` airports in every view.

**Acceptance**

```sql
SELECT route_key, route_name FROM project_dw.dim_route WHERE route_name = 'UNK-UNK';
```

The row exists in the dimension but appears in no Top-N result.

---

## G8. Medallion naming

- [x] Added the mapping table to `README.md`.
- [x] Copied the mapping table into `Phase3/Docs/Business_Insights_Report.md` (page 1).
- [x] No physical tables were renamed.

| Layer | Project object |
|---|---|
| Bronze (raw) | `project_staging.stg_*_raw` |
| Quality gate / quarantine | `stg_rejected_rows`, `dq_check_result` |
| Silver (clean) | `project_staging.stg_*_clean` |
| Dimensional DW | `project_dw` — 8 dimensions, 4 facts |
| Gold (marts) | `project_reporting` — views and materialized views |
| Audit | `etl_batch`, `etl_run_log` |

**Acceptance:** mapping present in both places.

---

## G9. Hierarchies

- [x] Verified all 18 hierarchy columns exist in `project_dw` (7 date, 5 airport, 2 airline, 4 route). No `ALTER TABLE` or backfill needed.
- [x] Added `Phase3/02_olap_queries.sql` with a `ROLLUP` (State → Airport) and a `CUBE` (Airline × Season), both labelled with `GROUPING()`.
- [x] Ran both smoke tests live: subtotal rows (`ALL AIRPORTS`, `ALL SEASONS`) appear with the expected grouping flags.

**Acceptance:** both queries run and produce labelled subtotal rows.

---

## G10. KPI mapping decision

- [x] Team-defined mapping adopted (D2 — no separate instructor sign-off needed):

| Handout KPI | Project equivalent |
|---|---|
| Revenue | Passengers / seats from `fact_route_demand` |
| Orders | Flights operated — `COUNT(*)` from `fact_flight` |
| Customers | Distinct routes or airports served |
| Channel | Airline or Season |
| Product → Category → Region | Route → Airport → State |

- [x] Put the agreed table on page 1 of `Phase3/Docs/Business_Insights_Report.md`, with a `Power BI name` column fixing the field labels.
- [x] Identical names are specified for the Power BI model (`Passengers`, `Seats`, `Flights`, `Routes Served`, `Airports Served`, `Airline`, `Season`, `Route`, `Airport`, `State`).

**Acceptance:** written confirmation recorded in `PROJECT_CONTEXT.md` or the report.

---

# Part B — Additional gaps from project review

## X1. Weather → delay join not built

- [x] Convert NOAA UTC hours to airport local time in ETL via `stg_airport_raw.time_zone` → `stg_weather_clean.observation_local` (D4).
- [x] Live load caught the 2024-12-31 boundary created by local conversion; `07_fact_loads.sql` now filters local dates to `2025-01-01`–`2026-08-31`.
- [x] `vw_weather_delay` joins on airport + local date + scheduled departure hour and is restricted to **2025-01-01 → 2025-08-27**.
- [x] Weather YoY is stated as impossible in the view header and in the report limitations; no such chart is produced.

**Closes:** BR3, Q7. **Live verification:** `vw_weather_delay` returns 123,355 rows with
0 bad keys (null airport/date/hour); one scatter/box chart can be produced from it.

---

## X2. Delay-cause share not analysed

- [x] `vw_delay_cause_share` gives five cause percentages by season from the delay-minute denominator.
- [x] Cancelled and diverted rows are excluded from both numerator and denominator; the denominator is stated in the view comment.
- [x] Verified the source anomaly has not returned:

  ```sql
  SELECT COUNT(*) AS bad_cancelled
  FROM project_dw.fact_flight
  WHERE is_cancelled
    AND (dep_delay_min IS NOT NULL OR arr_delay_min IS NOT NULL);
  -- 0
  ```

**Closes:** BR2, Q4. **Live verification:** result above is `0`; five cause shares sum
to 100.00 / 100.00 / 100.00 / 99.99% per season (rounding in Winter).

---

## X3. Congestion counts from a 25% sample

- [x] No raw sampled `COUNT(*)` is presented as flights-per-day.
- [x] `vw_hourly_congestion_scaled` carries `scale_factor = 4`; `vw_airport_demand` uses full T-100 `departures_performed`.
- [x] Added the congestion caveat to the Business Insights limitations section.

**Closes:** Q6. **Acceptance:** no unscaled congestion count appears in any chart or report.

---

## X4. Script numbering still wrong beyond G4

Renaming only the DQ script leaves this numeric order: `00, 01, 02, 03, 04, 06, 07, 08, 09` — dimensions and facts still load **before** staging.

- [x] Renumbered staging loads: `08_staging_loads.sql` → `05_staging_loads.sql` (D3).
- [x] Kept `06_dimension_loads.sql` and `07_fact_loads.sql`.
- [x] Kept DQ as `09_data_quality_checks.sql` (G4).
- [x] Resulting order: `00 → 01 → 02 → 03 → 04 → Python → 05 → 06 → 07 → 08 → 09` (G3 baseline at `08`).
- [x] Updated every run-order diagram and command list.
- [ ] Verify with a fresh database run in plain filename order (no `psql` on this machine).

**Acceptance:** numeric order == documented run order. Coordinate with G4 and G6 before renaming.

---

## X5. Documentation drift from submitted Phase 1

- [x] Added an **errata / change log** section to `PROJECT_CONTEXT.md` and `reference.md` covering:
  - one year → 2025 + 2026 Jan–Aug;
  - 15 weather airports → 30 stations;
  - schema `dw` → `project_staging` / `project_dw` / `project_reporting`;
  - "no multi-year trends" → like-for-like YoY as a documented extension.
- [x] Do **not** rewrite the submitted Phase 1 PDFs.
- [x] Restated the thesis as **factors → delays → passenger impact** in `Phase3/Docs/Business_Insights_Report.md`; YoY is an explicitly supporting slice.
- [x] Added the Phase 1 → Phase 2 scope reconciliation and the no-fare / no-2026-weather facts to the same report.

**Acceptance:** an evaluator can reconcile Phase 1 intent with Phase 2 delivery in one place.

---

## X6. Audit trail / re-run gaps

- [x] `06` logs one row per dimension (8 rows); dimensions are upserts, so the count is the post-run dimension size.
- [x] `07` logs one row per fact (4 rows); each fact deletes its batch first, so the count is rows written by this run.
- [x] `05` truncates all raw staging tables with `RESTART IDENTITY` before `\copy`, keeping `raw_id` and the `% 4` sample stable.
- [x] `05` logs rows read / inserted / rejected for each clean table; the flight stream reconciles read = inserted + rejected.

**Acceptance:** re-running the pipeline twice does not double-count rows.

---

# Part C — Decisions that gate the rest

| ID | Decision | Chosen outcome | Blocks | Status |
|---|---|---|---|---|
| D1 | Full fact load or larger documented sample (G1) | **25% sample** — `raw_id % 4 = 0`, 2,932,587 flight rows (live verified) | G2, G3, indexing report | `[x]` |
| D2 | KPI mapping (G10) | **Team-defined mapping** — Passengers→Revenue, Flights→Orders, Routes/Airports→Customers, Airline/Season→Channel | Power BI page 1, insights report | `[x]` |
| D3 | Scope of script renumbering (X4 + G4) | **Full renumber** — `08`→`05`, DQ→`09`; numeric order now matches run order | G5, G6, all docs | `[x]` |
| D4 | Weather local-time conversion method (X1) | **Pre-convert in ETL** — `stg_weather_clean.observation_local` populated in `05_staging_loads.sql` | Q7 view and chart | `[x]` |

---

# Part D — Order of work

| Step | Tasks | Depends on |
|---:|---|---|
| 1 | D1–D4 decisions | — |
| 2 | X4 + G4 + G5 + G6 — script hygiene and renames | D3 |
| 3 | G1 + G2 + G3 — data, reconciliation, baseline | D1 |
| 4 | G7 + G8 + G9 + X5 — analytics safety and docs | 2 |
| 5 | X1 + X2 + X3 — the factor analyses | 3, 4, D4 |
| 6 | G10 — KPI mapping into reports | D2 |
| 7 | Phase 3 B3 views → B1/B2 SQL → B4 indexing → B5 Power BI → B6 insights → B7 presentation | 5, 6 |

Steps 5–8 in the original plan can then run in parallel across team members, because the views and decisions are settled first.

---

## North star

After every box is ticked, the deliverables should still answer the original defense in this order:

1. **The effect** — delays and cancellations vary by time and place (Q1, Q6).
2. **The causes** — carrier, NAS/security/late aircraft, schedule, congestion, weather, aircraft (Q2–Q5, Q7, Q10).
3. **The consequence** — demand, load factor and high-demand/low-reliability routes (Q8, Q9).
4. **The context** — like-for-like Jan–Aug YoY, clearly labelled as supporting evidence rather than the story.
