# Phase 3 Evaluation Prep

**Project:** Null Pointers, Aviation Reliability & Performance Data Warehouse (DL3004)
**Phase 3 weight:** 30 marks (Analytical SQL 10, OLAP 5, Dashboard 10, Business Insights 5)

**Basis for this file.** All five Phase 3 SQL files (`01`-`05`), the Phase 3 reports, the dashboard specification, the presentation outline, the handout (`Planning/DWBI_Lab_Phase_3.md`) and the README. **Not run:** no query was executed against the database; every figure comes from the committed reports.

---

## 1. 60-second pitch

Phase 2 built the warehouse; Phase 3 makes it a decision-support system. We answer one question: what affects flight delays, and what does that mean for reliability, routes and passengers? Twelve analytical queries and two OLAP queries answer the ten business questions, nine Gold views in `project_reporting` feed Power BI, an indexing study shows 3x to 130x speed-ups with reproducible EXPLAIN evidence, and the result is three management actions: protect the ATL-MCO evening rotations, add turn buffer in the 18:00-20:00 bank, and pre-position staff on forecast precipitation days.

---

## 2. Marks map and deliverable status

| Component | Marks | Evidence to show | Core claim | Be ready for |
|---|---:|---|---|---|
| Analytical SQL | 10 | `01` (Q1-Q10b), `03` and `04` views, `05` indexing evidence | Aggregates, window functions, ranking and a cross-fact join, all with Unknown members filtered | Why a minimum-flight filter; sample vs full population |
| OLAP implementation | 5 | `02`: ROLLUP State > Airport, CUBE Airline x Season | Subtotals and grand totals labelled with `GROUPING` | ROLAP vs MOLAP/HOLAP/DOLAP; what each subtotal row means |
| Dashboard | 10 | `Dashboard_Specification.md`; three Power BI pages | Page 1 effect, page 2 causes, page 3 decision | The retail-to-aviation KPI mapping |
| Business insights | 5 | Business Insights Report, deck, two insight reports | Evidence chain from effect to cause to consequence to action | Limits of the sample; association vs cause |

| # | Handout deliverable | Format | Status |
|---|---|---|---|
| 1 | Analytical SQL queries | SQL | Ready: `01_analytical_queries.sql` |
| 2 | OLAP queries | SQL | Ready: `02_olap_queries.sql` |
| 3 | Reporting views | SQL | Ready: `03` and `04` (names differ from the handout, see section 8) |
| 4 | Indexing report | PDF | Ready: Indexing Performance Report |
| 5 | Power BI dashboard | PBIX | **Built**: Power BI Project at `Phase3/PowerBI_Dashboard/PowerBI/Aviation.pbip` |
| 6 | Dashboard screenshots | PDF | **PNGs ready**: `Phase3/PowerBI_Dashboard/Screenshots/`; combine into one PDF |
| 7 | Business insights report | PDF | Ready: `Phase3/Reports/Business_Insights_Report.pdf` |
| 8 | Final presentation | PPT | Ready: `Phase3/Presentation/Aviation_Reliability_and_Performance_Final_Presentation.pptx` |

---

## 3. Numbers to know cold

| Item | Value |
|---|---|
| Coverage | 2025-01 to 2026-08, 20 months; weather ends 2025-08-27 |
| Flight fact | 2,932,587 rows, 25% deterministic sample (`raw_id % 4 = 0`) of 11,730,351 |
| Route demand fact | 232,281 rows, full T-100 load |
| Queries | 12 analytical (Q1, Q2, Q3, Q4, Q5a, Q5b, Q6, Q7, Q8, Q9, Q10a, Q10b) plus 2 OLAP |
| Views | 9 in `project_reporting`: 5 in `03`, 4 in `04` |
| Delay causes | Late aircraft 37.4-41.3%, carrier 31.2-35.5%, NAS 19.5-24.3%, weather 4.6-7.5%, security about 0.1% |
| Weather | 27.87 vs 13.70 min departure delay, precipitation vs clear |
| Schedule | 06:00 4.13 min; 20:00 24.26 min; Sunday 17.89, Monday 16.39 |
| Demand | LAX-JFK 2,477,031 passengers at 88.0%; 845.2 M passengers 2025, 563.7 M to Aug 2026 |
| Cross-fact | ATL-MCO June 2025: 41.5% on-time, 31.72 min; cells hold 90-141 sampled flights |
| YoY (Jan-Aug) | +1.13 min departure, -0.09 min arrival |
| Indexing | 404.6 -> 22.8 ms (B-tree), 126.4 -> 1.0 ms (partial), 67.0 -> 1.5 ms (covering); partition 404.6 -> 133.0 ms warm, 6,612 -> 246 ms cold |

---

## 4. Suggested 10-minute walkthrough

1. **Thesis and architecture (1 min).** Bronze, Silver, Gold mapping; the D2 KPI mapping table.
2. **Analytical SQL (2 min).** Q1 (window functions), Q4 (cause share), Q9 (cross-fact join). Say the population rules once: sample for flights, full for demand.
3. **OLAP (1.5 min).** Run both queries; point at the `row_type` column.
4. **Views (1 min).** List the nine views; show that `UNK-UNK` returns zero rows.
5. **Indexing (2 min).** One before/after pair, then partition pruning.
6. **Dashboard and insights (2 min).** Three pages, then the three actions.
7. **Limitations (0.5 min).** 25% sample, no fares, weather 2025 only.

---

## 5. Concrete examples to quote

- **Two grains in one join (Q9).** Demand is monthly and flights are daily, so `date_key` cannot be joined directly. Both are reduced to year, month, route and airline first, then joined through the conformed dimensions.
- **Cause shares.** Shares use cause minutes, not flight counts, and exclude cancelled and diverted flights (their cause columns are NULL by rule). Each season sums to 100%.
- **Scaled congestion.** Raw `COUNT(*)` on a 25% sample is never a flights-per-day figure. `vw_hourly_congestion_scaled` carries `scale_factor = 4`; airport demand comes from the full `departures_performed`.
- **`is_peak` is not the worst hour.** 20:00-21:00 are worse than 17:00-19:00 but flagged off-peak, so charts use `hour_of_day`.
- **Unknown members.** `UNK-UNK` (261 T-100 rows, 14.8 M passengers) stays in the dimension for audit and is filtered inside every view, so no Top-N can surface it.

---

## 6. Likely questions and short answers

### Analytical SQL

**Which SQL features did you use?** Aggregates (`SUM`, `AVG`, `COUNT`), `FILTER` clauses, CTEs, window functions (`LAG`, running `SUM OVER`, a 3-month moving average with `ROWS BETWEEN`, `RANK`), `HAVING` thresholds and `LIMIT` Top-N.

**Why minimum-flight filters (100, 500, 1,000)?** So one bad flight cannot top a ranking; the threshold is stated in each query comment.

**How is on-time defined?** A completed flight (not cancelled, not diverted) with arrival delay under 15 minutes. Cancelled and diverted flights are excluded from the denominator.

**Why does Q9 only show 90-141 flights per cell?** The flight side is a 25% sample. We say so: the ranking picks routes to investigate and does not give a precise on-time rate.

### OLAP

**ROLLUP vs CUBE?** ROLLUP follows one hierarchy (State, then Airport) and gives airport detail, state subtotals and a grand total. CUBE gives every combination of Airline and Season: detail, airline subtotal, season subtotal and grand total.

**How do you tell subtotal rows apart?** `GROUPING()` returns 1 where a column is rolled up; the `CASE` labels it ('ALL STATES', 'State subtotal', 'Grand total').

**ROLAP, MOLAP, HOLAP or DOLAP?** ROLAP: PostgreSQL aggregates the relational fact at query time and the Gold views sit on top. MOLAP would pre-build a cube, HOLAP mixes both, DOLAP runs a desktop cube.

### Reporting views

**Why filter `-1` inside the view?** So no chart or Top-N downstream can show an Unknown member by accident.

**Why two cause-share views?** `vw_delay_cause_season` (`03`) and `vw_delay_cause_share` (`04`) use the same logic; the dashboard uses `vw_delay_cause_share`. Say so before being asked.

### Query optimisation

**What did EXPLAIN ANALYZE show?** Before and after for five index types on a scratch copy, `project_perf.fact_flight_plain`, with estimated cost and actual time moving in the same direction. The warehouse tables are not changed.

**Which index gave the biggest gain?** Partial index on cancelled flights (126.4 -> 1.0 ms) and the covering `INCLUDE` index (67.0 -> 1.5 ms, index-only scan).

**Why do the cold and warm partition numbers differ?** 6,612 vs 246 ms was the first, cold run; 404.6 vs 133.0 ms is the warm re-run. The ordering is the same, only the absolute times move with the cache.

**Why was merge join fastest in Lab 9?** The small dimension tables were already ordered; all three joins returned the identical 4,347 rows.

### Dashboard and insights

**What are Revenue, Orders and Customers here?** No fare or customer data exists, so Revenue is Passengers and Seats, Orders is Flights, Customers is Routes and Airports served (decision D2).

**Is aircraft age a cause of delay?** No causal claim. It is confounded by airline and route mix, and `dim_aircraft` is one FAA snapshot with Type 1 upserts.

**What decision does the dashboard support?** Page 3: act first on busy routes with poor on-time performance, add turn buffer in the evening bank, and plan for precipitation days.

---

## 7. Live demo queries

Run each once before the evaluation. All are read-only.

**7.1 Views exist**
```sql
SELECT table_name FROM information_schema.views
WHERE table_schema = 'project_reporting' ORDER BY 1;   -- 9 views
```

**7.2 Unknown route is filtered**
```sql
SELECT count(*) FROM project_reporting.vw_route_demand_ranking
WHERE route_name = 'UNK-UNK';                          -- expected 0
```

**7.3 Cause shares sum to 100**
```sql
SELECT season,
       carrier_pct + weather_pct + nas_pct + security_pct + late_aircraft_pct AS share_total
FROM project_reporting.vw_delay_cause_share;           -- 100 per season
```

**7.4 ROLLUP and CUBE.** Run the two statements in `Phase3/02_olap_queries.sql`.

**7.5 Index before and after.** Run `Phase3/05_indexing_queries.sql` (it drops its own experiment indexes first). Show section 2a, then section 3.

**7.6 Sample size**
```sql
SELECT count(*) FROM project_dw.fact_flight;           -- 2,932,587
```

Do **not** run `Phase2/99_reset_database.sql` during the demo; it drops all schemas.

---

## 8. Gaps and what I would add before the evaluation

Ranked by marks at risk.

1. **Assemble the dashboard screenshots PDF (10 marks).** The dashboard is built and the three page PNGs are committed, but they are not yet combined into the single screenshots PDF the handout asks for. This is the largest remaining risk.
2. **Add the three handout view names as thin aliases.** The handout lists `vw_monthly_sales`, `vw_customer_analysis` and `vw_product_performance`; the project maps them only inside Power BI. A grader searching the SQL will not find them. Aliases such as `vw_monthly_sales AS SELECT * FROM vw_flight_monthly` are a few lines.
3. **Add a three-level ROLLUP and the other OLAP operations.** The handout example is Region > Category > Product; ours is two levels. A Year > Quarter > Month rollup on `dim_date`, plus one slice and one dice query, would cover the roll-up, drill-down, slice and dice the README promises.
4. **Add one timed materialized view.** The indexing report records the trade-off only qualitatively. One `REFRESH MATERIALIZED VIEW` timing would close it.
5. **Re-run `05_indexing_queries.sql` once** for a second warm-cache pass before quoting timings.
6. **Update the README.** It still reports 28 checks with one warning and 469,214 sampled flights; the current state is 30 of 30 checks and 2,932,587 flights.
7. **Confirm the D2 KPI mapping with the instructor.** The report says no sign-off is needed; a one-line confirmation protects the Dashboard marks.
