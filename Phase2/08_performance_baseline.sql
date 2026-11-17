-- Section 1: plain-table performance baseline for Phase 3 indexing tests.
-- Run after 07_fact_loads.sql and before 09_data_quality_checks.sql.
-- The copy is deliberately unpartitioned and unindexed so EXPLAIN ANALYZE can
-- compare "before" against the partitioned project_dw.fact_flight on the same rows.
-- project_perf is not referenced by any DQ or FK check.

CREATE SCHEMA IF NOT EXISTS project_perf;

DROP TABLE IF EXISTS project_perf.fact_flight_plain;
CREATE TABLE project_perf.fact_flight_plain AS
SELECT * FROM project_dw.fact_flight;

ANALYZE project_perf.fact_flight_plain;
ANALYZE project_dw.fact_flight;

-- Section 2: baseline - plain table has no index and no partition pruning.
-- Expected plan: Seq Scan on fact_flight_plain.
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM project_perf.fact_flight_plain
WHERE date_key BETWEEN 20250701 AND 20250731;

-- Section 3: optimized - partitioned table prunes to the 2025_07 partition
-- and uses the date_key index.
-- Expected plan: Append with one partition plus Index Only Scan / Bitmap scan.
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM project_dw.fact_flight
WHERE date_key BETWEEN 20250701 AND 20250731;

-- Section 4: acceptance - both counts must match.
SELECT
    (SELECT count(*) FROM project_perf.fact_flight_plain) AS plain_rows,
    (SELECT count(*) FROM project_dw.fact_flight) AS partitioned_rows;
