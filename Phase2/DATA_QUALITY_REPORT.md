# Phase 2 — Data Quality Report

**Project:** Null Pointers — Aviation Reliability & Performance Data Warehouse (DL3004)
**Script:** `Phase2/09_data_quality_checks.sql`
**Results table:** `project_staging.dq_check_result`
**Status:** See section 6 for the executed results.
**Update note:** section 6 records the final 25% load (`raw_id % 4 = 0`). `09_data_quality_checks.sql` was re-run after replacing both `DO` blocks with plain CTEs; the result is still 30/30 passing checks with 2,932,587 flight rows, 2,912,318 aircraft-route rows and 171,047 weather rows. The later `05`/`07` syntax refactor is not yet live-reloaded, so these figures remain authoritative. The earlier 1-in-25 figures are retained only as history.

---

## 1. Purpose

This report records the automated checks that run at the end of the Phase 2 load.
Every check writes one row to `project_staging.dq_check_result` with an observed
value, an expected value, a pass flag, a severity and a note. The table is truncated
at the start of each run, so it always reflects the latest execution.

---

## 2. Check catalogue

### 2.1 Volume checks (severity `FAIL`)

| Check | Expected | Rationale |
|---|---:|---|
| `dim_date volume` | ≥ 100 | Must cover 2025 and 2026 |
| `dim_airport volume` | ≥ 100 | Airport seed contains 2,036 rows |
| `fact_flight volume` | ≥ 10,000 | 2025 alone has 7 million rows |
| `fact_route_demand volume` | ≥ 10,000 | Requires T-100 data |
| `fact_airport_weather volume` | ≥ 10,000 | 30 stations × 2025 observations |
| `fact_aircraft_route volume` | ≥ 10,000 | Factless fact row count |

### 2.2 Referential integrity checks (severity `FAIL`)

For every fact foreign key, the script counts rows with no matching dimension row:

- `fact_flight`: `date_key`, `sched_dep_time_key`, `airline_key`,
  `origin_airport_key`, `dest_airport_key`, `route_key`, `aircraft_key`,
  `status_key` — **8 checks**
- `fact_route_demand`: `date_key`, `airline_key`, `route_key` — **3 checks**
- `fact_airport_weather`: `date_key`, `time_key`, `airport_key`,
  `weather_condition_key` — **4 checks**
- `fact_aircraft_route`: `date_key`, `aircraft_key`, `route_key`,
  `airline_key` — **4 checks**

All 19 checks expect **0 orphan rows**. Unmatched source keys are mapped to the
`-1` Unknown dimension members during the fact load, so a non-zero count indicates
a join defect rather than expected late-arriving data. The script computes these
counts in four CTEs (one per fact) and emits all 19 named checks; it no longer uses
dynamic SQL.

### 2.3 Business rule checks

| Check | Severity | Rule |
|---|---|---|
| `cancelled flights with delay minutes` | `FAIL` | Cancelled flights must not carry departure or arrival delay measures |
| `active flights missing dep_delay` | `FAIL` | Every non-cancelled flight must carry a delay measure (prevents a vacuous pass above) |
| `unknown member usage` | `INFO` | Count of facts mapped to surrogate key `-1`; inspect if high |
| `flight reconciliation batch <n>` | `INFO` | `fact_flight` rows for the latest batch must equal the expected 25% sample of `stg_flight_clean` (`raw_id % 4 = 0`) |
| `distance reconciliation batch <n>` | `FAIL` | Sum of `distance_miles` in the fact must equal the same 25% sample in clean staging |

---

## 3. Interpretation

- `FAIL` means the Phase 2 load is not acceptable without investigation.
- `WARN` means a discrepancy that may be explainable (for example a fact-load
  deduplication) but must be documented.
- `INFO` is an observation, not a defect.
- The row-count reconciliation is the strongest end-to-end control: it proves
  that every cleaned flight row in the 25% sample reached the fact table.
- The distance reconciliation extends that proof from row counts to an additive
  measure, so a load that drops or duplicates distance cannot pass on counts alone.
- The `active flights missing dep_delay` check exists because BTS exports numbers
  with two decimals (`-3.00`). An integer-only regex silently nulled every delay;
  the cancelled-flight rule then passed vacuously. Both the transform and the
  guard check are now in place.

---

## 4. Known limitations carried into the checks

1. **Partial-year data.** 2026 On-Time and T-100 stop at August; checks that compare
   years must use like-for-like M1–M8. NOAA has no 2026 data at all, so weather YoY
   is not possible from the published sources.
2. **FAA snapshot.** The registry is a single current extract. Deregistered aircraft
   appear only in `DEREG.txt`, so historical aircraft attributes are approximate.
3. **Weather time zone.** Weather observations are UTC and irregular; the fact rounds
   to the hour, which is a modelling simplification rather than a defect.
4. **Surrogate-key unknowns.** Some flight tail numbers will not match the FAA
   snapshot and will use `dim_aircraft` key `-1`. The INFO check quantifies this.

---

## 5. How to reproduce

```
psql -d aviation_dw -f Phase2/09_data_quality_checks.sql
SELECT check_name, severity, observed, expected, passed, notes
FROM project_staging.dq_check_result
ORDER BY passed, check_name;
```

---

## 6. Executed results

Executed on `aviation_dw` after the final `05 → 09` reload, and re-run after the
`09` CTE refactor with identical results.
**30 checks ran: 30 passed, 0 warnings, 0 failures.** The `severity` column is the
impact *if* a check fails; the `passed` column is the outcome.

The cancelled-flight delay anomaly is resolved: 2,880,977 of 2,932,587 sampled
flights carry a departure delay, and all 51,610 cancelled flights keep `NULL`
delay measures.

| Check | Severity | Observed | Expected | Passed |
|---|---|---:|---:|:---:|
| dim_date volume | FAIL | 731 | 100 | PASS |
| dim_airport volume | FAIL | 2,036 | 100 | PASS |
| fact_flight volume | FAIL | 2,932,587 | 10,000 | PASS |
| fact_route_demand volume | FAIL | 232,281 | 10,000 | PASS |
| fact_airport_weather volume | FAIL | 171,047 | 10,000 | PASS |
| fact_aircraft_route volume | FAIL | 2,912,318 | 10,000 | PASS |
| orphan fact_flight.date_key | FAIL | 0 | 0 | PASS |
| orphan fact_flight.time_key | FAIL | 0 | 0 | PASS |
| orphan fact_flight.airline_key | FAIL | 0 | 0 | PASS |
| orphan fact_flight.origin_key | FAIL | 0 | 0 | PASS |
| orphan fact_flight.dest_key | FAIL | 0 | 0 | PASS |
| orphan fact_flight.route_key | FAIL | 0 | 0 | PASS |
| orphan fact_flight.aircraft_key | FAIL | 0 | 0 | PASS |
| orphan fact_flight.status_key | FAIL | 0 | 0 | PASS |
| orphan route_demand.date_key | FAIL | 0 | 0 | PASS |
| orphan route_demand.airline_key | FAIL | 0 | 0 | PASS |
| orphan route_demand.route_key | FAIL | 0 | 0 | PASS |
| orphan weather.date_key | FAIL | 0 | 0 | PASS |
| orphan weather.time_key | FAIL | 0 | 0 | PASS |
| orphan weather.airport_key | FAIL | 0 | 0 | PASS |
| orphan weather.condition_key | FAIL | 0 | 0 | PASS |
| orphan aircraft_route.date_key | FAIL | 0 | 0 | PASS |
| orphan aircraft_route.aircraft_key | FAIL | 0 | 0 | PASS |
| orphan aircraft_route.route_key | FAIL | 0 | 0 | PASS |
| orphan aircraft_route.airline_key | FAIL | 0 | 0 | PASS |
| cancelled flights with delay minutes | FAIL | 0 | 0 | PASS |
| active flights missing dep_delay | FAIL | 0 | 0 | PASS |
| unknown member usage | INFO | 102,821 | | PASS (INFO) |
| flight reconciliation batch 1 | INFO | 2,932,587 | 2,932,587 | PASS (INFO) |
| distance reconciliation batch 1 | FAIL | 2,480,795,409 | 2,480,795,409 | PASS |

### 6.1 No non-passing check

- **`cancelled flights with delay minutes` — 0 rows.** The fact load clears all
  seven delay columns for cancelled flights (`CASE WHEN is_cancelled THEN NULL ELSE
  ... END`).
- **`active flights missing dep_delay` — 0 rows.** This check prevents the first
  check from passing vacuously when every delay measure is NULL; 2,880,977 active
  flights carry a departure delay value.
- **`flight reconciliation batch 1` — INFO, 2,932,587 vs 2,932,587.** The expected
  value is the documented 25% sample of clean staging (`raw_id % 4 = 0`).
- **`distance reconciliation batch 1` — 2,480,795,409 vs 2,480,795,409.** The sum of
  `distance_miles` matches the same 25% staging sample.
- **`unknown member usage` — INFO, 102,821 rows.** These remain in the dimensions
  for audit but are filtered inside every Gold reporting view.

### 6.2 Warehouse analytics (evidence the model is queryable)

**Flights by month — 2,932,587-row 25% sample covering all 20 published
months (2025-01 to 2026-08).**

| Year | Month | Flights | Cancelled | Avg dep delay | Avg arr delay |
|---:|---:|---:|---:|---:|---:|
| 2025 | 01 | 131,400 | 4,069 | 10.47 | 3.95 |
| 2025 | 02 | 122,956 | 1,848 | 11.41 | 5.49 |
| 2025 | 03 | 146,252 | 1,629 | 11.20 | 5.41 |
| 2025 | 04 | 142,446 | 1,199 | 10.46 | 5.80 |
| 2025 | 05 | 148,258 | 1,574 | 14.09 | 10.14 |
| 2025 | 06 | 149,840 | 2,324 | 19.33 | 15.80 |
| 2025 | 07 | 154,652 | 3,715 | 21.52 | 17.51 |
| 2025 | 08 | 147,710 | 1,588 | 13.92 | 8.97 |
| 2025 | 09 | 138,493 | 738 | 8.13 | 2.33 |
| 2025 | 10 | 148,934 | 814 | 10.22 | 5.56 |
| 2025 | 11 | 139,518 | 3,522 | 11.54 | 6.27 |
| 2025 | 12 | 141,793 | 2,197 | 18.48 | 13.30 |
| 2026 | 01 | 132,233 | 6,133 | 12.72 | 6.05 |
| 2026 | 02 | 125,384 | 2,824 | 11.17 | 3.92 |
| 2026 | 03 | 149,048 | 4,423 | 16.60 | 10.14 |
| 2026 | 04 | 145,856 | 1,321 | 10.51 | 4.58 |
| 2026 | 05 | 149,793 | 1,378 | 12.82 | 6.44 |
| 2026 | 06 | 148,872 | 2,460 | 17.70 | 11.81 |
| 2026 | 07 | 154,884 | 3,999 | 21.37 | 15.68 |
| 2026 | 08 | 150,250 | 2,711 | 18.52 | 13.68 |

The summer peak (June–July 2025 and July 2026, average departure delay 19–22 min)
and the September 2025 trough (8.13 min) are visible. Like-for-like M1–M8 comparison
shows 2026 departure delays are on average ~1.1 min higher than 2025 (15.18 vs
14.05 min). January 2026 also has the highest cancellation count (6,133), consistent
with winter disruption.

**Route demand by year — full T-100 CLASS F load.**

| Year | Route-month rows | Passengers | Seats | Departures |
|---:|---:|---:|---:|---:|
| 2025 | 138,597 | 845,242,741 | 1,066,506,009 | 8,335,263 |
| 2026 | 93,684 | 563,656,180 | 712,331,175 | 5,589,460 |

**Top named routes by passengers, 2025 (full T-100 load).** `UNK-UNK` (261 rows,
14.8 M passengers) is the `-1` Unknown route member: T-100 airport codes absent
from the 2,036-row airport seed. It is excluded from this business ranking.

| Route | Passengers | Seats | Load factor % |
|---|---:|---:|---:|
| LAX–JFK | 1,463,719 | 1,685,835 | 86.8 |
| JFK–LAX | 1,448,659 | 1,693,981 | 85.5 |
| ORD–LGA | 1,387,132 | 1,620,612 | 85.6 |
| LGA–ORD | 1,382,413 | 1,622,975 | 85.2 |
| LAX–SFO | 1,365,324 | 1,651,121 | 82.7 |
| ATL–MCO | 1,357,669 | 1,602,267 | 84.7 |
| SFO–LAX | 1,342,956 | 1,653,358 | 81.2 |
| MCO–ATL | 1,339,829 | 1,603,352 | 83.6 |
| LAS–LAX | 1,231,064 | 1,626,104 | 75.7 |

**Weather — top stations by fact rows (full 171,047-row load).** BWI, DCA, FLL,
LGA, LAS and DTW each contribute 5,712 hourly observations after hour-grain
aggregation.

**Flight status distribution in the sample:** 2,216,997 On-time (75.6%),
655,195 Delayed (22.3%), 51,610 Cancelled (1.8%), 8,785 Diverted (0.3%).

### 6.3 Sampling method and limitation

The full 11.7 M-row flight join exhausted local disk on the earlier validation
machine, so the pipeline uses a deterministic systematic **25% sample**
(`raw_id % 4 = 0`, **no `LIMIT`**) for both `fact_flight` (2,932,587 rows) and
`fact_aircraft_route` (2,912,318 rows). It covers **2025-01-01 to 2026-08-31 — all 20
months published by the sources**. Clean staging (11,730,351 flights), all 8
dimensions, route demand (232,281 aggregated rows) and weather (171,047 aggregated
rows after local-date filtering) are loaded **in full**.

The earlier 1-in-25 validation sample (`raw_id % 25 = 0`) produced 469,214 flight
rows and 99,950 aircraft-route rows. It is retained only as history; every figure
in sections 6.1–6.4 above is from the final 25% load.

### 6.4 Dimension and fact row counts

| Layer | Table | Rows |
|---|---|---:|
| Dimension | `dim_date` | 731 |
| Dimension | `dim_time` | 25 |
| Dimension | `dim_airline` | 15 |
| Dimension | `dim_airport` | 2,036 |
| Dimension | `dim_route` | 7,345 |
| Dimension | `dim_aircraft` | 319,418 |
| Dimension | `dim_flight_status` | 5 |
| Dimension | `dim_weather_condition` | 3 |
| Fact | `fact_flight` | 2,932,587 (sampled) |
| Fact | `fact_route_demand` | 232,281 |
| Fact | `fact_airport_weather` | 171,047 |
| Fact | `fact_aircraft_route` | 2,912,318 (sampled) |

### 6.5 Performance baseline

`08_performance_baseline.sql` now records `EXPLAIN (ANALYZE, BUFFERS)` for the same
July 2025 date-window count on the plain copy and the partitioned fact. On the
final 25% sample:

| Table | Plan | Execution time |
|---|---|---:|
| `project_perf.fact_flight_plain` | Parallel Seq Scan | 6,612 ms |
| `project_dw.fact_flight` | Parallel Index Only Scan on `fact_flight_2025_07` | 246 ms |

Both sides returned 2,932,587 rows. The `08` re-run refreshes `project_perf` but
does not change any warehouse fact table.
