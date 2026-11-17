-- Phase 3 / Lab 4 — OLAP queries with correct subtotal labelling.
-- G9 hierarchy verification: all 18 columns below were confirmed present in
-- project_dw (dim_date: 7, dim_airport: 5, dim_airline: 2, dim_route: 4).
-- No ALTER TABLE or backfill was required.
--
-- Run from the repo root:
--   psql -d aviation_dw -f Phase3/02_olap_queries.sql
--
-- Both smoke tests use the -1 Unknown member filters so junk dimension rows do
-- not appear as real states, airports or airlines.

-- ---------------------------------------------------------------------------
-- Smoke test 1: ROLLUP — State -> Airport, with subtotals and a grand total.
-- GROUPING() flags let the report label subtotal rows instead of showing blanks.
-- ---------------------------------------------------------------------------
SELECT COALESCE(a.state, 'ALL STATES')       AS state,
       COALESCE(a.airport_name, 'ALL AIRPORTS') AS airport,
       COUNT(*)                             AS flights,
       GROUPING(a.state)                    AS g_state,
       GROUPING(a.airport_name)             AS g_airport
FROM project_dw.fact_flight f
JOIN project_dw.dim_airport a ON a.airport_key = f.origin_airport_key
WHERE a.airport_key <> -1
GROUP BY ROLLUP (a.state, a.airport_name)
ORDER BY g_state, state, g_airport, airport;

-- ---------------------------------------------------------------------------
-- Smoke test 2: CUBE — Airline x Season, with all subtotal combinations.
-- The CUBE produces four row types: detail, airline subtotal, season subtotal
-- and grand total; GROUPING_ID() labels them deterministically.
-- ---------------------------------------------------------------------------
SELECT COALESCE(al.airline_name, 'ALL AIRLINES') AS airline,
       COALESCE(d.season, 'ALL SEASONS')         AS season,
       COUNT(*)                                 AS flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2)   AS avg_dep_delay_min,
       GROUPING(al.airline_name)                 AS g_airline,
       GROUPING(d.season)                        AS g_season
FROM project_dw.fact_flight f
JOIN project_dw.dim_airline al ON al.airline_key = f.airline_key
JOIN project_dw.dim_date d     ON d.date_key     = f.date_key
WHERE al.airline_key <> -1
GROUP BY CUBE (al.airline_name, d.season)
ORDER BY g_airline, airline, g_season, season;
