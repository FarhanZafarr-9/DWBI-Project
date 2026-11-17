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

-- Acceptance: both counts must match.
SELECT
    (SELECT count(*) FROM project_perf.fact_flight_plain) AS plain_rows,
    (SELECT count(*) FROM project_dw.fact_flight) AS partitioned_rows;
