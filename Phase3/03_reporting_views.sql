-- Phase 3 / Labs 2, 12, 13 — Gold-layer reporting views for Power BI.
-- G7: every Unknown member is filtered INSIDE the view, so no downstream
-- chart or Top-N query can accidentally surface the -1 row or UNK-UNK route.
-- Re-runnable: CREATE OR REPLACE VIEW.
--
-- Run from the repo root:
--   psql -d aviation_dw -f Phase3/03_reporting_views.sql

-- ---------------------------------------------------------------------------
-- Monthly flight volume and reliability. Filters airline, route and both
-- airport keys so a junk dimension row cannot inflate a trend line.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_flight_monthly AS
SELECT d.year,
       d.month,
       to_char(d.full_date, 'Mon') AS month_name,
       COUNT(*) AS flights,
       COUNT(*) FILTER (WHERE f.is_cancelled) AS cancelled,
       COUNT(*) FILTER (WHERE f.is_diverted) AS diverted,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min,
       ROUND(AVG(f.arr_delay_min)::numeric, 2) AS avg_arr_delay_min
FROM project_dw.fact_flight f
JOIN project_dw.dim_date d ON d.date_key = f.date_key
WHERE f.airline_key <> -1
  AND f.route_key <> -1
  AND f.origin_airport_key <> -1
  AND f.dest_airport_key <> -1
GROUP BY d.year, d.month, to_char(d.full_date, 'Mon');

-- ---------------------------------------------------------------------------
-- Route reliability. UNK-UNK is excluded because route_key = -1 is filtered.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_route_reliability AS
SELECT r.route_name,
       r.origin_code,
       r.dest_code,
       r.distance_band,
       COUNT(*) AS flights,
       COUNT(*) FILTER (WHERE f.is_cancelled) AS cancelled,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_dw.fact_flight f
JOIN project_dw.dim_route r ON r.route_key = f.route_key
WHERE f.route_key <> -1
  AND f.origin_airport_key <> -1
  AND f.dest_airport_key <> -1
GROUP BY r.route_name, r.origin_code, r.dest_code, r.distance_band;

-- ---------------------------------------------------------------------------
-- Origin-airport delay ranking. Unknown airports are filtered in the view.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_airport_delay AS
SELECT a.iata_code,
       a.airport_name,
       a.state,
       COUNT(*) AS flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_dw.fact_flight f
JOIN project_dw.dim_airport a ON a.airport_key = f.origin_airport_key
WHERE f.origin_airport_key <> -1
  AND f.route_key <> -1
GROUP BY a.iata_code, a.airport_name, a.state;

-- ---------------------------------------------------------------------------
-- Full T-100 demand ranking. This fact is a full load; UNK-UNK is still
-- excluded so the -1 Unknown route never appears in a passenger ranking.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_route_demand_ranking AS
SELECT r.route_name,
       r.origin_code,
       r.dest_code,
       d.year,
       SUM(q.passengers) AS passengers,
       SUM(q.seats) AS seats,
       ROUND(100.0 * SUM(q.passengers) / NULLIF(SUM(q.seats), 0), 1) AS load_factor_pct
FROM project_dw.fact_route_demand q
JOIN project_dw.dim_route r ON r.route_key = q.route_key
JOIN project_dw.dim_date d ON d.date_key = q.date_key
WHERE q.route_key <> -1
GROUP BY r.route_name, r.origin_code, r.dest_code, d.year;

-- ---------------------------------------------------------------------------
-- Delay-cause share by season. Cancelled and diverted rows are excluded from
-- the delay-minute denominator because their cause columns are NULL by rule.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_delay_cause_season AS
SELECT d.season,
       SUM(f.carrier_delay_min) AS carrier_min,
       SUM(f.weather_delay_min) AS weather_min,
       SUM(f.nas_delay_min) AS nas_min,
       SUM(f.security_delay_min) AS security_min,
       SUM(f.late_aircraft_delay_min) AS late_aircraft_min,
       SUM(f.carrier_delay_min) + SUM(f.weather_delay_min) + SUM(f.nas_delay_min)
         + SUM(f.security_delay_min) + SUM(f.late_aircraft_delay_min) AS total_min
FROM project_dw.fact_flight f
JOIN project_dw.dim_date d ON d.date_key = f.date_key
WHERE NOT f.is_cancelled
  AND NOT f.is_diverted
  AND f.route_key <> -1
GROUP BY d.season;

-- ---------------------------------------------------------------------------
-- Smoke tests (G7 acceptance).
-- ---------------------------------------------------------------------------
-- 1. The Unknown route must exist in the dimension ...
-- SELECT route_key, route_name FROM project_dw.dim_route WHERE route_name = 'UNK-UNK';
--    ... but must not appear in any reporting view Top-N:
SELECT * FROM project_reporting.vw_route_demand_ranking
WHERE route_name = 'UNK-UNK';

SELECT * FROM project_reporting.vw_route_reliability
WHERE route_name = 'UNK-UNK';

-- 2. No -1 airport key may leak into the airport view.
SELECT * FROM project_reporting.vw_airport_delay WHERE iata_code IS NULL;
