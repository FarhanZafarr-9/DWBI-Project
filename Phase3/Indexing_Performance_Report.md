# Indexing & Query Optimisation Report — Aviation Reliability & Performance

**Project:** Null Pointers — DL3004 Final Project  
**Scope:** Phase 3, Labs 9–11 (join techniques, indexing, partitioning)  
**Evidence script:** `Phase3/05_indexing_queries.sql`  
**Baseline script:** `Phase2/08_performance_baseline.sql`  
**Format note:** Markdown is the source of truth; generated PDF: `Phase3/Reports/Indexing_Performance_Report.pdf`.

---

## 1. Test setup

All timings are from `EXPLAIN (ANALYZE, BUFFERS)` on PostgreSQL 18, database `aviation_dw`.
The fact table has **2,932,587 rows** — the deterministic 25% sample (`raw_id % 4 = 0`)
of 11.7 M clean flights. The unpartitioned comparison copy is
`project_perf.fact_flight_plain`, created by `Phase2/08_performance_baseline.sql`.

The evidence script drops its five experiment indexes at the start of every run, so
each "before" plan is genuinely unindexed. Only `project_perf` is modified; no warehouse
fact or dimension row changes. Figures below are from the executed run; a second run of
the same script gives a warm-cache pair for each comparison.

**Warm-cache context.** The first baseline in `08` was **6,612 ms** plain versus **246 ms**
partitioned. In the later evidence run, after the tables had been cached, the same plain
count took **404.635 ms** and the partitioned count **133.025 ms**. Both comparisons show
the same ordering; the absolute times move with the cache state.

---

## 2. Lab 9 — join techniques

Same query on one week of January 2026, joined to `dim_airline` and `dim_date`. Each plan
was forced with `SET enable_hashjoin / enable_mergejoin / enable_nestloop = off`, then the
settings were reset. All three variants returned **4,347 rows** with the same average.

| Forced join | Main plan node | Estimated cost | Actual time | Rows |
|---|---|---|---:|---:|
| Nested loop | Nested Loop → Parallel Seq Scan on fact | 0.42..57,100.91 | 529.5 ms | 4,347 |
| Hash join | Hash Join → Parallel Seq Scan on fact | 39.63..56,952.49 | 581.7 ms | 4,347 |
| Merge join | Merge Join → Index Only Scan on `dim_date` | 58,905.63..58,940.53 | 465.8 ms | 4,347 |

**Reading.** The merge join had the lowest actual time here because the small dimensions
were already ordered; the hash join had the lowest startup cost. The important result is
that the planner can use all three physical operators on the same logical query, and the
answer is identical. For the small dimensions in this model the operator choice changes
hundreds of milliseconds, not the result.

---

## 3. Lab 10 — indexing before/after

| Query | Before plan / time | After plan / time | Index |
|---|---|---|---|
| July 2025 date count | Parallel Seq Scan, 404.6 ms | **Index Only Scan, 22.8 ms** | B-tree on `date_key` |
| ATL + July 2025 | Index Scan on date, 98.2 ms | **Bitmap Scan, 3.4 ms** | Composite (`origin_airport_key`, `date_key`) |
| Cancelled, Jan 2026 | Index Scan on date, 126.4 ms | **Index Only Scan, 1.0 ms** | Partial, `WHERE is_cancelled` |
| `airline_key = 1` | Parallel Seq Scan, 361.2 ms | **Bitmap Scan, 34.9 ms** | Hash index |
| Origin-key delay aggregate | Bitmap Scan, 67.0 ms | **Index Only Scan, 1.5 ms** | Covering, `INCLUDE (dep_delay_min)` |

Estimated cost moved in the same direction as execution time. Examples:

- Date count: `0.00..56,876` → `0.43..3,390` (Index Only Scan).
- Cancelled count: `0.43..5,275` → `0.29..54` (partial Index Only Scan).
- Airline equality: `0.00..53,820` → `0.00..3,151` (bitmap on hash index).

**What each index proved.**

| Type | Why it helped | Trade-off |
|---|---|---|
| B-tree | Range predicate on `date_key` | One extra structure to maintain on every load |
| Composite | Leading key equality + second key range | Larger than two single-column indexes; only useful in this column order |
| Partial | Index holds only cancelled rows (51,610 sampled), so it is tiny | Only helps queries that state `is_cancelled` |
| Hash | Fast equality lookup on an integer key | No range scans; rarely chosen over B-tree |
| Covering `INCLUDE` | Aggregate reads the index only, never the heap | Extra storage for the included delay column; slower inserts |

---

## 4. Lab 11 — partition pruning

`fact_flight` is range-partitioned by `date_key` into 24 monthly partitions plus a default.
The July 2025 count scanned **only `fact_flight_2025_07`**:

```
Parallel Index Only Scan using fact_flight_2025_07_date_key_idx
  on fact_flight_2025_07 fact_flight
(cost=0.42..3680.73 rows=65774) (actual time=3.992..52.890 rows=52619 loops=3)
Execution Time: 133.025 ms
```

The same count on the unpartitioned plain copy scanned the whole table (404.635 ms).
Partitioning removes irrelevant months from the plan before execution; the B-tree on the
plain copy reduces the scan but cannot skip whole tables.

**Acceptance:** both tables returned **2,932,587 rows** after all experiments.

---

## 5. Materialized views (Lab 11)

The base-table side of the comparison is covered above. The Gold layer publishes the
reusable aggregates as views in `03_reporting_views.sql` and factor views in
`04_factor_analysis_views.sql`. Timed `REFRESH MATERIALIZED VIEW` figures are not included
in this report because no materialized view has been created yet; the trade-off is recorded
qualitatively: a materialized view trades refresh time and storage for a pre-computed answer,
which is worthwhile for the delay-cause and monthly roll-ups used by every dashboard page.

---

## 6. Conclusion

| Technique | Best result | Where to use it |
|---|---|---|
| Forced join operator | 466–582 ms across variants | Small dimension joins; planner choice is safe |
| B-tree / composite / partial | up to 130× faster than a full scan | Date filters, airport + month filters, status slices |
| Hash index | 10× faster on equality | Equality-only lookups |
| Covering `INCLUDE` | 45× faster than bitmap scan | Numeric aggregates over a narrow key |
| Monthly partitioning | 3× faster than plain table, 50× vs first cold baseline | Every fact query with a date window |

The warehouse keeps the eight `fact_flight` indexes and the monthly partitions from
`03_dw_tables.sql`; the experiment indexes exist only on `project_perf`. That keeps the
load path simple while still giving the report reproducible before/after evidence.

---

## 7. Limitations

- Timings come from one executed run. Re-run `05_indexing_queries.sql` for a second
  warm-cache pass before quoting them in a presentation.
- All counts are from the 25% flight sample; rates and plan shapes are valid, raw counts
  are not full volumes.
- `EXPLAIN` costs are planner estimates in arbitrary units; compare them within one query,
  never across different queries or machines.
- No production index was added or removed: `project_dw` is unchanged by this experiment.
