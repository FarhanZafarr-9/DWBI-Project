-- Phase 3 / Lab 4 — OLAP queries with correct subtotal labelling.
-- G9 hierarchy verification: all hierarchy columns below were confirmed present
-- in project_dw (dim_date, dim_airport, dim_airline). No ALTER or backfill needed.
--
-- ROLAP note: these queries aggregate the live relational fact table at query
-- time. MOLAP pre-aggregates into a cube, HOLAP mixes the two, and DOLAP runs a
-- desktop cube. This project is ROLAP: PostgreSQL + reporting views.
--
-- Run from the repo root:
--   psql -d aviation_dw -f Phase3/02_olap_queries.sql
--
-- Both queries filter -1 Unknown members, and all counts are from the 25%
-- sampled fact. The CASE/GROUPING labels follow the Lab 4 style.

-- ---------------------------------------------------------------------------
-- 1. ROLLUP — State > Airport, with a state subtotal and a grand total.
-- Grain: one row per airport, per state subtotal, or grand total.
-- ---------------------------------------------------------------------------
SELECT CASE WHEN GROUPING(a.state) = 1 THEN 'ALL STATES'
            ELSE a.state::TEXT END AS state,
       CASE WHEN GROUPING(a.airport_name) = 1 THEN 'ALL AIRPORTS'
            ELSE a.airport_name END AS airport,
       CASE
           WHEN GROUPING(a.airport_name) = 0 THEN 'Airport detail'
           WHEN GROUPING(a.state) = 0 THEN 'State subtotal'
           ELSE 'Grand total'
       END AS row_type,
       COUNT(*) AS sampled_flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_dw.fact_flight f
JOIN project_dw.dim_airport a ON a.airport_key = f.origin_airport_key
WHERE a.airport_key <> -1
  AND f.route_key <> -1
GROUP BY ROLLUP (a.state, a.airport_name)
ORDER BY GROUPING(a.state), a.state,
         GROUPING(a.airport_name), a.airport_name;

-- ---------------------------------------------------------------------------
-- 2. CUBE — Airline x Season, with all four subtotal combinations.
-- Explicit GROUPING flags label each row type without bit-order ambiguity.
-- ---------------------------------------------------------------------------
SELECT CASE WHEN GROUPING(al.airline_name) = 1 THEN 'ALL AIRLINES'
            ELSE al.airline_name END AS airline,
       CASE WHEN GROUPING(d.season) = 1 THEN 'ALL SEASONS'
            ELSE d.season::TEXT END AS season,
       CASE
           WHEN GROUPING(al.airline_name) = 0
            AND GROUPING(d.season) = 0 THEN 'Airline + Season detail'
           WHEN GROUPING(al.airline_name) = 0 THEN 'Airline subtotal (all seasons)'
           WHEN GROUPING(d.season) = 0 THEN 'Season subtotal (all airlines)'
           ELSE 'Grand total'
       END AS row_type,
       COUNT(*) AS sampled_flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_dw.fact_flight f
JOIN project_dw.dim_airline al ON al.airline_key = f.airline_key
JOIN project_dw.dim_date d     ON d.date_key     = f.date_key
WHERE al.airline_key <> -1
  AND f.route_key <> -1
GROUP BY CUBE (al.airline_name, d.season)
ORDER BY GROUPING(al.airline_name), al.airline_name,
         GROUPING(d.season), d.season;
