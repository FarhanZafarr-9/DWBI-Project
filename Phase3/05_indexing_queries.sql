-- Phase 3 / Labs 9-11 — join, index and partition experiments.
--
-- Run from the repo root:
--   psql -d aviation_dw -f Phase3/05_indexing_queries.sql
--
-- Section 1 forces each physical join on the same query (Lab 9).
-- Section 2 compares before/after EXPLAIN for B-tree, composite, partial, hash
-- and covering indexes (Lab 10). All index DDL is on project_perf.fact_flight_plain,
-- the scratch copy built by Phase2/08. No warehouse table or fact row is changed.
-- Section 3 shows partition pruning on project_dw.fact_flight (Lab 11).
-- Every run drops the experiment indexes first, so a re-run gives a clean
-- "before" measurement. Report the warm-cache timing after a second run.
--
-- Capture the plans into the indexing report Markdown; this file only produces
-- the evidence.

-- ---------------------------------------------------------------------------
-- 0. Reset experiment indexes on the scratch copy.
-- ---------------------------------------------------------------------------
DROP INDEX IF EXISTS project_perf.idx_plain_date_key;
DROP INDEX IF EXISTS project_perf.idx_plain_origin_date;
DROP INDEX IF EXISTS project_perf.idx_plain_cancelled_date;
DROP INDEX IF EXISTS project_perf.idx_plain_airline_hash;
DROP INDEX IF EXISTS project_perf.idx_plain_origin_cover;
ANALYZE project_perf.fact_flight_plain;

-- ---------------------------------------------------------------------------
-- 1. Join techniques (Lab 9) — same query, one join operator enabled at a time.
-- One week of 2026 keeps the forced nested loop cheap; all plans must return
-- the same count and average.
-- ---------------------------------------------------------------------------
-- 1a. Nested loop: disable hash and merge joins.
SET enable_hashjoin = off;
SET enable_mergejoin = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) AS flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_perf.fact_flight_plain f
JOIN project_dw.dim_airline al ON al.airline_key = f.airline_key
JOIN project_dw.dim_date d     ON d.date_key     = f.date_key
WHERE f.date_key BETWEEN 20260101 AND 20260107
  AND al.carrier_code = 'DL';
RESET enable_hashjoin;
RESET enable_mergejoin;

-- 1b. Hash join: disable nested loop and merge join.
SET enable_nestloop = off;
SET enable_mergejoin = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) AS flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_perf.fact_flight_plain f
JOIN project_dw.dim_airline al ON al.airline_key = f.airline_key
JOIN project_dw.dim_date d     ON d.date_key     = f.date_key
WHERE f.date_key BETWEEN 20260101 AND 20260107
  AND al.carrier_code = 'DL';
RESET enable_nestloop;
RESET enable_mergejoin;

-- 1c. Merge join: disable nested loop and hash join.
SET enable_nestloop = off;
SET enable_hashjoin = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) AS flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_perf.fact_flight_plain f
JOIN project_dw.dim_airline al ON al.airline_key = f.airline_key
JOIN project_dw.dim_date d     ON d.date_key     = f.date_key
WHERE f.date_key BETWEEN 20260101 AND 20260107
  AND al.carrier_code = 'DL';
RESET enable_nestloop;
RESET enable_hashjoin;

-- ---------------------------------------------------------------------------
-- 2a. B-tree on date_key — date-range filter, before and after.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM project_perf.fact_flight_plain
WHERE date_key BETWEEN 20250701 AND 20250731;

CREATE INDEX idx_plain_date_key
    ON project_perf.fact_flight_plain (date_key);
ANALYZE project_perf.fact_flight_plain;

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM project_perf.fact_flight_plain
WHERE date_key BETWEEN 20250701 AND 20250731;

-- ---------------------------------------------------------------------------
-- 2b. Composite (origin_airport_key, date_key) — two-column filter.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*), ROUND(AVG(dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_perf.fact_flight_plain
WHERE origin_airport_key = (SELECT airport_key FROM project_dw.dim_airport
                            WHERE iata_code = 'ATL')
  AND date_key BETWEEN 20250701 AND 20250731;

CREATE INDEX idx_plain_origin_date
    ON project_perf.fact_flight_plain (origin_airport_key, date_key);
ANALYZE project_perf.fact_flight_plain;

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*), ROUND(AVG(dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_perf.fact_flight_plain
WHERE origin_airport_key = (SELECT airport_key FROM project_dw.dim_airport
                            WHERE iata_code = 'ATL')
  AND date_key BETWEEN 20250701 AND 20250731;

-- ---------------------------------------------------------------------------
-- 2c. Partial B-tree — only cancelled flights, plus a date filter.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM project_perf.fact_flight_plain
WHERE is_cancelled
  AND date_key BETWEEN 20260101 AND 20260131;

CREATE INDEX idx_plain_cancelled_date
    ON project_perf.fact_flight_plain (date_key) WHERE is_cancelled;
ANALYZE project_perf.fact_flight_plain;

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM project_perf.fact_flight_plain
WHERE is_cancelled
  AND date_key BETWEEN 20260101 AND 20260131;

-- ---------------------------------------------------------------------------
-- 2d. Hash index — equality lookup on an integer key.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM project_perf.fact_flight_plain
WHERE airline_key = 1;

CREATE INDEX idx_plain_airline_hash
    ON project_perf.fact_flight_plain USING HASH (airline_key);
ANALYZE project_perf.fact_flight_plain;

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM project_perf.fact_flight_plain
WHERE airline_key = 1;

-- ---------------------------------------------------------------------------
-- 2e. Covering index — INCLUDE lets the aggregate use an index-only scan.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT origin_airport_key,
       ROUND(AVG(dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_perf.fact_flight_plain
WHERE origin_airport_key BETWEEN 1 AND 20
GROUP BY origin_airport_key;

CREATE INDEX idx_plain_origin_cover
    ON project_perf.fact_flight_plain (origin_airport_key) INCLUDE (dep_delay_min);
ANALYZE project_perf.fact_flight_plain;

EXPLAIN (ANALYZE, BUFFERS)
SELECT origin_airport_key,
       ROUND(AVG(dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_perf.fact_flight_plain
WHERE origin_airport_key BETWEEN 1 AND 20
GROUP BY origin_airport_key;

-- ---------------------------------------------------------------------------
-- 3. Partition pruning (Lab 11) — the same count on the partitioned fact.
-- The plan should scan only fact_flight_2025_07, unlike 2a's plain Seq Scan.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM project_dw.fact_flight
WHERE date_key BETWEEN 20250701 AND 20250731;

-- ---------------------------------------------------------------------------
-- 4. Acceptance — both tables still hold the same rows after all experiments.
-- ---------------------------------------------------------------------------
SELECT (SELECT COUNT(*) FROM project_perf.fact_flight_plain) AS plain_rows,
       (SELECT COUNT(*) FROM project_dw.fact_flight) AS partitioned_rows;
