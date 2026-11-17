# Aviation Reliability & Performance DW: Phase 2 Gap Closure and Phase 3 Plan

**DL3004 Final Project | Team: Null Pointers**
**Scope:** (A) gaps left in Phase 2 and how to close them, (B) how Phase 3 deliverables should be targeted, with the lab each one is graded against.

> Column and object names in code examples are illustrative. Match them to `Phase2/03_dw_tables.sql` before running anything.

---

## 0. Where the project stands

| Phase | Weight | Status |
|-------|-------:|--------|
| Phase 1: Design | 30% | Submitted |
| Phase 2: Implementation (physical DW + ETL) | 40% | Complete and validated: 30 DQ checks, 30 pass, 0 warning, 0 fail |
| Phase 3: Analytics & BI | 30% | Reporting views built in `project_reporting`; charts and dashboards pending |

Phase 2 is solid. The gaps below are small, but two of them (sampling and missing performance baselines) directly weaken Phase 3 if left alone.

---

# Part A: Phase 2 gaps

## Summary

| ID | Gap | Priority | Effort |
|----|-----|----------|--------|
| G1 | `fact_flight` and `fact_aircraft_route` are sampled (1 in 25) | **High** | Medium |
| G2 | The reconciliation check warns because of the sample | **High** | Low |
| G3 | No un-indexed / non-partitioned baseline for performance labs | **High** | Low |
| G4 | `09_data_quality_checks.sql` is numbered first but runs last | Medium | Low |
| G5 | Python ETL lives under `Phase1/`, not `Phase2/` | Medium | Low |
| G6 | Hardcoded CSV path in `05_staging_loads.sql` | Medium | Low |
| G7 | `UNK-UNK` route and 102,821 Unknown-member facts can pollute rankings | Medium | Low |
| G8 | Medallion naming not stated (Lab 13 expects Bronze/Silver/Gold) | Medium | Low |
| G9 | Hierarchies needed for ROLLUP/DAX not verified | Medium | Low |
| G10 | No revenue or customer measure (fares dropped) | Medium | Decision |

---

### G1. Sampled fact tables

**What.** `fact_flight` holds 2,932,587 of 11,730,351 clean rows — a **25% sample** (`raw_id % 4 = 0`, decision D1). `fact_aircraft_route` is sampled the same way (2,912,318 rows). The cause was local disk exhaustion during the full join.

**Why it matters.**
- Raw counts and sums in Phase 3 (flights, delayed minutes, cancellations) will be about 25x too low. Rates and averages stay valid.
- Labs 9, 10 and 11 are before/after performance comparisons. On under 500k rows the plans may look identical, so the indexing report has little to show.
- An evaluator comparing `stg_flight_clean` to `fact_flight` will see a 25x gap.

**How to close it (best first).**
1. **Month-by-month full load into the existing monthly partitions.** Insert one month at a time (`WHERE flight_date >= '2025-01-01' AND flight_date < '2025-02-01'`), `COMMIT` and `VACUUM` between batches. This keeps temp space small. 20 batches cover 2025-01 to 2026-08.
2. If disk is still the limit, **raise the sample** (for example `% 5`, about 2.3M rows) and state it plainly in the reports.
3. Whichever you pick, document the final row counts in `SUBMISSION_REPORT.md`.

**Done when.** `fact_flight` row count equals the expected count (full, or the documented sample) and the reconciliation check passes (see G2).

---

### G2. Reconciliation warning

**What.** The earlier check compared 469,214 fact rows against 11,730,351 clean rows and warned. It now compares against the expected 25% sample and logs INFO (decision D2).

**Why.** The Phase 2 handout explicitly grades "Accuracy: reconciliation". A permanent warning there is the easiest mark to lose.

**How.** Make the check compare against what should have loaded:

```sql
-- expected = clean rows that pass the load filter (and sample rule, if still sampling)
SELECT
  (SELECT COUNT(*) FROM project_staging.stg_flight_clean WHERE raw_id % 4 = 0) AS expected,
  (SELECT COUNT(*) FROM project_dw.fact_flight)                                        AS observed;
```

Add a second accuracy check on a measure, for example total distance or total passengers in staging vs DW.

**Done when.** `dq_check_result` shows 28 of 28 passed, or the sample note is a documented INFO row rather than a warning.

---

### G3. No performance baselines

**What.** The DW already has 8 indexes and 24 monthly partitions. Labs 9 to 11 need a "before" state without them.

**Why.** An index or partitioning comparison is only meaningful against a plain table.

**How.** Build a baseline copy outside the loaded schema (keep it out of the DQ and FK checks). Implemented as `Phase2/08_performance_baseline.sql`, run between `07` and `09`:

```sql
CREATE SCHEMA IF NOT EXISTS project_perf;

CREATE TABLE project_perf.fact_flight_plain AS
SELECT * FROM project_dw.fact_flight;          -- no PK, no indexes, not partitioned
ANALYZE project_perf.fact_flight_plain;
```

Use `fact_flight_plain` for every "before" plan, and `project_dw.fact_flight` for every "after" plan.

**Done when.** The plain copy exists and its row count matches `project_dw.fact_flight`.

---

### G4. Script order

**What.** `09_data_quality_checks.sql` must run last but is numbered fifth.

**Why.** Evaluators run scripts in numeric order and will hit the checks before any data is loaded.

**How.** Rename to `09_data_quality_checks.sql`. Update the README run-order diagram, `Phase2/README.md`, `SUBMISSION_REPORT.md`, and both PDF reports.

---

### G5. ETL scripts location

**What.** The Python ETL was under `Phase1/02_Data_Pack/scripts`; it is now at `Phase2/etl_python/05_prepare_staging.py` and still reads the Phase 1 data pack.

**Why.** The Phase 2 handout lists "ETL Scripts SQL/Python" as a Phase 2 deliverable.

**How.** Move or copy to `Phase2/etl_python/` and update the README commands. Keep Phase 1 download scripts where they are.

---

### G6. Hardcoded path

**What.** `05_staging_loads.sql` contained an absolute CSV path.

**Why.** It fails on any teammate's or evaluator's machine.

**How.** Use a repo-relative literal path in each `\copy`:

```sql
\copy project_staging.stg_flight_raw FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_flight_raw.csv WITH (FORMAT csv, HEADER true)
```

Run psql from the repo root and document that in `Phase2/README.md`. A psql
variable was tested first but psql 18 does not substitute variables inside
`\copy` arguments, so the relative literal is the portable solution.

---

### G7. Unknown members in analytics

**What.** 102,821 facts reference the `-1` Unknown member. `UNK-UNK` (261 T-100 rows, 14.8M passengers) is not a real route.

**Why.** Without filtering, `UNK-UNK` tops every route-demand ranking and Unknown airports distort geography.

**How.** Exclude them inside the reporting views rather than relying on a note:

```sql
WHERE r.route_key <> -1 AND f.origin_airport_key <> -1
```

---

### G8. Medallion naming (Lab 13)

**What.** The design already is a medallion architecture but is not described that way.

**Why.** Lab 13 and the sample architecture diagram grade "Bronze -> Silver -> Gold".

**How.** Add this mapping to the README and the Phase 3 reports. No renaming of tables needed.

| Medallion layer | Project object |
|-----------------|----------------|
| Bronze (raw) | `project_staging.stg_*_raw` |
| Quality gate / quarantine | `stg_rejected_rows`, `dq_check_result` |
| Silver (clean) | `project_staging.stg_*_clean` |
| Dimensional DW | `project_dw` (8 dimensions, 4 facts) |
| Gold (marts) | `project_reporting` (views and materialized views) |
| Audit | `etl_batch`, `etl_run_log` |

---

### G9. Hierarchies

**What.** ROLLUP, drill-down and DAX time intelligence need hierarchies.

**Why.** Missing attributes mean last-minute schema changes during Phase 3.

**How.** Verify and, if absent, add (small `ALTER TABLE` plus update):

- `dim_date`: year, quarter, month, month name, week, is_holiday
- `dim_airport`: state/region, city, airport name, code
- `dim_airline`: carrier name and code
- `dim_route`: origin, destination, route label

---

### G10. Revenue and customers

**What.** DB1B fares were dropped, so there is no revenue. There is no customer entity.

**Why.** The Phase 3 handout shows Revenue, Orders and Customers KPIs.

**How.** Agree this mapping with the instructor, then use it everywhere:

| Handout KPI | Project equivalent |
|-------------|--------------------|
| Revenue | Passengers (and seats) from `fact_route_demand` |
| Orders | Flights operated (`COUNT` of `fact_flight`) |
| Customers | Distinct routes or airports served (or passengers) |
| Channel (CUBE) | Airline, or Season |
| Product -> Category -> Region | Route -> Airport -> State |

Put the agreed mapping on page 1 of the Business Insights report.

---

### Optional bonus items from the sample architecture

Only if time allows, in this order of cost-benefit:

1. Lineage table (`project_reporting.data_lineage`: source -> bronze -> silver -> DW -> gold -> Power BI).
2. Materialized views as the Gold layer (needed for Phase 3 anyway).
3. SCD Type 2 on one dimension. This is the hardest one because the FAA registry is a single snapshot; skip if short on time.

---

# Part B: Phase 3 plan

## Guiding principles

1. **Every deliverable maps to a lab technique.** Name the lab in each file header so graders can tick it off.
2. **Answer the project's business story:** "what affects aviation" and "how it affects" (delay causes, congestion, aircraft, demand).
3. **Show evidence, not claims.** Every insight cites the view and query it came from.
4. **Compare like-for-like.** 2026 covers M1-M8 only, so YoY compares Jan-Aug 2026 against Jan-Aug 2025. Weather ends 2025-08-27 and has no YoY.

## Marks and lab alignment

| Component | Marks | Aligned labs |
|-----------|------:|--------------|
| Analytical SQL | 10 | Lab 1, Lab 12 (measures as SQL) |
| OLAP implementation | 5 | Lab 4 |
| Dashboard | 10 | Labs 2, 12, 13 |
| Business insights | 5 | Lab 13 capstone |
| **Total** | **30** | |

Indexing (Labs 9 to 11) is a deliverable but has no mark line of its own. It feeds the Analytical SQL and Dashboard marks through the performance story, and it is the evidence for CLO 3.

## Repository layout to add

```
Phase3/
├── 01_analytical_sql.sql
├── 02_olap_queries.sql
├── 03_reporting_views.sql          # views + materialized views
├── 04_indexing_and_partitioning.sql
├── Indexing_Report.md / .pdf
├── PowerBI/
│   ├── Aviation_DW.pbix
│   └── screenshots/
├── Dashboard_Screenshots.pdf
├── Business_Insights_Report.md / .pdf
└── Final_Presentation.pptx
```

---

## B1. Analytical SQL (10 marks)

**What.** 8 to 12 queries answering the 10 Phase 1 business questions, using `SUM`, `AVG`, `COUNT`, `GROUP BY`, `HAVING`, Top-N, window functions.

**Why.** Lab 1 and CLO 4 ("use analytic SQL to aggregate, analyze, report and model data"). The handout's own example is monthly revenue with growth.

**How.**
- One query per business question, each with a comment header: question, tables used, interpretation.
- Must include at least one of each:
  - **Trend with growth:** monthly flights/passengers with `LAG` for MoM growth.
  - **Top-N:** worst 10 airports by average departure delay, with a minimum-flights filter.
  - **Delay-cause breakdown:** carrier / weather / NAS / security / late aircraft share by season.
  - **Ranking:** `RANK()` or `DENSE_RANK()` of airlines by on-time %.
  - **Cumulative / moving average:** `SUM() OVER (ORDER BY ...)`.
  - **Aircraft age vs delay.**
  - **Demand vs reliability:** high-load-factor routes with low on-time % (joins two facts through conformed dimensions).

```sql
-- Monthly flights and growth (like-for-like months)
SELECT d.year, d.month,
       COUNT(*) AS flights,
       ROUND(100.0 * (COUNT(*) - LAG(COUNT(*)) OVER (ORDER BY d.year, d.month))
             / NULLIF(LAG(COUNT(*)) OVER (ORDER BY d.year, d.month), 0), 2) AS growth_pct
FROM project_dw.fact_flight f
JOIN project_dw.dim_date d ON d.date_key = f.date_key
GROUP BY d.year, d.month
ORDER BY d.year, d.month;
```

---

## B2. OLAP queries (5 marks)

**What.** `ROLLUP`, `CUBE`, and optionally `GROUPING SETS`, with correct subtotal labelling.

**Why.** Lab 4. The handout asks for product, category, region and grand totals, and a two-dimension CUBE.

**How.**

```sql
-- ROLLUP: State -> Airport (-> Route) with subtotals and a grand total
SELECT COALESCE(a.state, 'ALL STATES')   AS state,
       COALESCE(a.airport_name, 'ALL')   AS airport,
       COUNT(*)                          AS flights,
       GROUPING(a.state) AS g_state, GROUPING(a.airport_name) AS g_airport
FROM project_dw.fact_flight f
JOIN project_dw.dim_airport a ON a.airport_key = f.origin_airport_key
WHERE a.airport_key <> -1
GROUP BY ROLLUP (a.state, a.airport_name)
ORDER BY g_state, state, g_airport, airport;

-- CUBE: Airline x Season
SELECT COALESCE(al.airline_name, 'ALL AIRLINES') AS airline,
       COALESCE(d.season, 'ALL SEASONS')         AS season,
       ROUND(AVG(f.dep_delay_min), 2)            AS avg_dep_delay
FROM project_dw.fact_flight f
JOIN project_dw.dim_airline al ON al.airline_key = f.airline_key
JOIN project_dw.dim_date d     ON d.date_key     = f.date_key
GROUP BY CUBE (al.airline_name, d.season);
```

Add a short note comparing ROLAP, MOLAP, HOLAP and DOLAP and stating that this project is ROLAP (Lab 4 asks for it).

---

## B3. Reporting views and the Gold layer

**What.** The three handout views plus materialized views, all in `project_reporting`.

**Why.** Lab 11 (materialized views, pre-aggregation) and Lab 13 (Gold). Views also give Power BI a clean, stable source and hide Unknown members (G7).

**How.**

| Object | Type | Purpose |
|--------|------|---------|
| `vw_monthly_sales` -> `vw_monthly_operations` | view | Monthly flights, delay rate, cancellation rate, passengers |
| `vw_customer_analysis` -> `vw_airline_airport_analysis` | view | Airline x airport reliability and demand |
| `vw_product_performance` -> `vw_route_performance` | view | Route-level demand, load factor, on-time % |
| `mv_delay_cause_monthly` | materialized view | Pre-aggregated delay causes by month and airline |
| `mv_airport_daily` | materialized view | Flights and delays per airport per day |
| `mv_route_month` | materialized view | Route x month demand and reliability |

Keep the handout's view names as aliases or in a comment so the grader can find `vw_monthly_sales`, `vw_customer_analysis` and `vw_product_performance`.

Include `REFRESH MATERIALIZED VIEW` in the script and time the refresh.

---

## B4. Query optimization and indexing report

**What.** One report covering Labs 9, 10 and 11, using the baselines from G3 and the full (or enlarged) fact table from G1.

**Why.** The Phase 3 handout asks for `EXPLAIN ANALYZE` before and after indexes, and a comparison of execution time and cost. The lab outline adds join techniques, index types and partition pruning.

**How.** Pick 3 to 4 representative queries (a date-range filter, an airport filter, a join of fact with two dimensions, an aggregate). For each, record:

| Query | Variant | Plan node | Estimated cost | Actual time (ms) | Rows |
|-------|---------|-----------|---------------:|-----------------:|-----:|
| Q1 | Plain table | Seq Scan | | | |
| Q1 | B-tree index | Index / Bitmap Scan | | | |
| Q1 | Partitioned | Pruned partitions | | | |

Sections:

1. **Join techniques (Lab 9).** Force Nested Loop, Hash and Merge on the same query using `SET enable_hashjoin = off`, `enable_mergejoin = off`, `enable_nestloop = off`. Compare estimated vs actual cost and time.
2. **Indexing (Lab 10).** B-tree, composite, partial (for example `WHERE cancelled`), hash, covering (`INCLUDE`). Show index-only and bitmap scans where the planner uses them.
3. **Partitioning (Lab 11).** Show partition pruning in the plan (`Subplans Removed` or only relevant partitions scanned). Partitioned vs plain table. One vertical partition, for example delay-cause columns split from `fact_flight`.
4. **Materialized views (Lab 11).** Query the base tables vs the materialized view and compare.
5. **Conclusion.** Which technique helped which query, and the trade-off (storage, load time, refresh).

Always `ANALYZE` after creating objects and run each query two to three times, reporting the warm-cache number.

---

## B5. Power BI dashboard (10 marks)

**What.** A three-page `.pbix` connected to `project_reporting`, plus screenshots as a PDF.

**Why.** Labs 2, 12 and 13. The handout fixes the page structure.

**How.**

**Model.** Import or DirectQuery the Gold views. Build a star: fact views joined to `dim_date`, `dim_airport`, `dim_airline`, `dim_route`. Mark `dim_date` as the date table.

**Page 1: Executive Overview**
- KPI cards: Flights, Passengers, On-time %, Cancellation %, Avg departure delay.
- Sales trend equivalent: monthly flights and on-time % line chart.
- Slicers: year, airline, airport state.

**Page 2: Detailed Analysis**
- Route/airline analysis: ranking bar chart and load-factor scatter.
- Regional analysis: map or state bar chart.
- Segmentation equivalent: airline reliability tiers (for example High, Medium, Low on-time %).
- Matrix or heatmap: Airport x Month delay rate.

**Page 3: Decision Page**
- One recommendation with its supporting numbers (see B6).

**DAX measures (Lab 12).**

```dax
Flights        = COUNTROWS ( fact_flight )
On-Time %      = DIVIDE ( CALCULATE ( [Flights], fact_flight[arr_delay_min] <= 15 ), [Flights] )
Cancel %       = DIVIDE ( CALCULATE ( [Flights], fact_flight[is_cancelled] = TRUE ), [Flights] )
Flights YTD    = TOTALYTD ( [Flights], dim_date[date] )
Flights YoY %  = DIVIDE ( [Flights] - CALCULATE ( [Flights], SAMEPERIODLASTYEAR ( dim_date[date] ) ),
                          CALCULATE ( [Flights], SAMEPERIODLASTYEAR ( dim_date[date] ) ) )
Airline Rank   = RANKX ( ALL ( dim_airline[airline_name] ), [On-Time %] )
```

Remember that 2026 stops at August. Add a "Jan-Aug only" slicer or filter so YoY is never compared across unequal periods.

---

## B6. Business insights report (5 marks)

**What.** A short PDF that turns the dashboard into decisions.

**Why.** The handout's Page 3 question is "what decision should management take?" The marks are for insight quality, not volume.

**How.** Structure:

1. **KPI mapping** (G10) in one table.
2. **3 to 5 insights**, each in the form: *Finding -> Evidence (view / chart) -> Implication.*
3. **Decision recommendations**, for example:
   - "Add schedule buffer on the top 5 late-aircraft-driven routes because late-aircraft delay accounts for X% of delay minutes."
   - "Prioritise ground-handling capacity at airports with the worst taxi-out times in summer."
   - "Review high-demand, low-reliability routes first: they affect the most passengers."
4. **Limitations:** sampling (if any remains), weather coverage ends 2025-08-27, 2026 ends August, FAA snapshot, no fares.

Every number in the report must be traceable to a query or a dashboard visual.

---

## B7. Final presentation

**What.** About 10 to 12 slides.

**Why.** It is the last Phase 3 deliverable and the place to show the full pipeline.

**How.** Suggested flow:

1. Problem and business questions
2. Architecture (medallion mapping from G8, with the sample diagram's layers)
3. Dimensional model (constellation: 4 facts, 8 dimensions)
4. ETL and data quality results (30 checks, quarantine, audit)
5. OLAP (ROLLUP/CUBE screenshot)
6. Performance results (before/after chart from B4)
7. Dashboard pages 1 to 3
8. Decisions and limitations
9. Team and contributions

---

## Recommended order of work

| Step | Task | Depends on |
|-----:|------|------------|
| 1 | Close G1 to G3 (full load or larger sample, reconciliation, baseline copy) | |
| 2 | Close G4 to G6 (rename, move ETL, path variable); update README and reports | |
| 3 | G7 to G9: Unknown filters, hierarchy check, medallion mapping | |
| 4 | G10: confirm KPI mapping with the instructor | |
| 5 | B3 reporting views and materialized views | 1, 3 |
| 6 | B1 analytical SQL and B2 OLAP | 5 |
| 7 | B4 indexing report | 1, 5 |
| 8 | B5 Power BI model and dashboard | 5 |
| 9 | B6 business insights | 6, 8 |
| 10 | B7 final presentation; final repo tidy | 9 |

Steps 6 to 8 can run in parallel across team members once step 5 is done.

---

## Final checklist before submission

- [ ] `fact_flight` row count matches the documented load (full or stated sample)
- [ ] `dq_check_result`: no failures, no unexplained warnings
- [ ] Scripts run cleanly in numeric order on a fresh database
- [ ] No absolute paths in any script
- [ ] `Phase3/` contains all 8 handout deliverables
- [ ] Every report names the lab technique it demonstrates
- [ ] Unknown members and `UNK-UNK` excluded from every ranking
- [ ] YoY uses Jan-Aug only
- [ ] Business Insights report states the KPI mapping and limitations
- [ ] README updated: status, run order, medallion mapping, Phase 3 contents
- [ ] GitHub repository link verified from a logged-out browser
