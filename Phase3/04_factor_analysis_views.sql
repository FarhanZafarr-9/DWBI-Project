-- Phase 3 / Labs 2, 12, 13 — factor-analysis views for the "what affects delays"
-- and "how it affects passengers" story.
--
-- X1: weather is joined on airport + local date + hour and restricted to
--     2025-01-01..2025-08-27. NOAA has no 2026 data, so weather YoY is impossible
--     with these sources and no such chart is produced.
-- X2: delay-cause share is computed on non-cancelled, non-diverted flights only;
--     the five cause minutes are the denominator, not flight counts.
-- X3: congestion uses the full T-100 departures_performed measure, or an
--     explicitly scaled flight count. Raw COUNT(*) from the 25% sample is never
--     presented as flights-per-day.
--
-- Run from the repo root:
--   psql -d aviation_dw -f Phase3/04_factor_analysis_views.sql

-- ---------------------------------------------------------------------------
-- X1: weather -> delay join, 2025 only.
-- The join keys are airport + local date + scheduled departure hour. Both keys
-- are asserted non-null by the smoke test at the end of this file.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_weather_delay AS
SELECT d.full_date,
       t.hour_of_day,
       a.iata_code,
       a.airport_name,
       wc.condition,
       w.temperature_c,
       w.visibility_m,
       w.wind_speed_ms,
       w.precipitation_mm,
       COUNT(*) AS flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min,
       ROUND(AVG(f.arr_delay_min)::numeric, 2) AS avg_arr_delay_min
FROM project_dw.fact_airport_weather w
JOIN project_dw.fact_flight f
  ON f.origin_airport_key = w.airport_key
 AND f.date_key = w.date_key
 AND f.sched_dep_time_key = w.time_key
JOIN project_dw.dim_date d ON d.date_key = w.date_key
JOIN project_dw.dim_time t ON t.time_key = w.time_key
JOIN project_dw.dim_airport a ON a.airport_key = w.airport_key
JOIN project_dw.dim_weather_condition wc
  ON wc.weather_condition_key = w.weather_condition_key
WHERE f.route_key <> -1
  AND f.origin_airport_key <> -1
  AND d.full_date BETWEEN DATE '2025-01-01' AND DATE '2025-08-27'
GROUP BY d.full_date, t.hour_of_day, a.iata_code, a.airport_name,
         wc.condition, w.temperature_c, w.visibility_m, w.wind_speed_ms,
         w.precipitation_mm;

-- ---------------------------------------------------------------------------
-- X2: delay-cause share by season. Cancelled and diverted flights are excluded
-- from the numerator AND the denominator. The five shares sum to 100% per
-- season whenever total cause minutes are positive.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_delay_cause_share AS
WITH cause AS (
    SELECT d.season,
           SUM(f.carrier_delay_min) AS carrier_min,
           SUM(f.weather_delay_min) AS weather_min,
           SUM(f.nas_delay_min) AS nas_min,
           SUM(f.security_delay_min) AS security_min,
           SUM(f.late_aircraft_delay_min) AS late_aircraft_min
    FROM project_dw.fact_flight f
    JOIN project_dw.dim_date d ON d.date_key = f.date_key
    WHERE NOT f.is_cancelled
      AND NOT f.is_diverted
      AND f.route_key <> -1
    GROUP BY d.season
), total AS (
    SELECT season, carrier_min, weather_min, nas_min, security_min,
           late_aircraft_min,
           carrier_min + weather_min + nas_min + security_min
             + late_aircraft_min AS total_min
    FROM cause
)
SELECT season,
       ROUND(100.0 * carrier_min / NULLIF(total_min, 0), 2) AS carrier_pct,
       ROUND(100.0 * weather_min / NULLIF(total_min, 0), 2) AS weather_pct,
       ROUND(100.0 * nas_min / NULLIF(total_min, 0), 2) AS nas_pct,
       ROUND(100.0 * security_min / NULLIF(total_min, 0), 2) AS security_pct,
       ROUND(100.0 * late_aircraft_min / NULLIF(total_min, 0), 2) AS late_aircraft_pct,
       total_min
FROM total;

-- ---------------------------------------------------------------------------
-- X3: airport demand from the FULL T-100 fact. This is the preferred source for
-- congestion counts because departures_performed is a complete measure.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_airport_demand AS
SELECT a.iata_code,
       a.airport_name,
       d.year,
       d.month,
       SUM(q.departures_performed) AS departures,
       SUM(q.passengers) AS passengers,
       SUM(q.seats) AS seats
FROM project_dw.fact_route_demand q
JOIN project_dw.dim_route r ON r.route_key = q.route_key
JOIN project_dw.dim_airport a ON a.iata_code = r.origin_code
JOIN project_dw.dim_date d ON d.date_key = q.date_key
WHERE q.route_key <> -1
  AND a.airport_key <> -1
GROUP BY a.iata_code, a.airport_name, d.year, d.month;

-- ---------------------------------------------------------------------------
-- X3: hourly congestion from the sampled flight fact, scaled explicitly by 4.
-- The scale_factor column travels with the estimate so no chart can quote the
-- raw sampled COUNT(*) as a full flights-per-day figure.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW project_reporting.vw_hourly_congestion_scaled AS
SELECT t.hour_of_day,
       d.year,
       d.month,
       COUNT(*) AS sampled_flights,
       4 AS scale_factor,
       COUNT(*) * 4 AS estimated_flights
FROM project_dw.fact_flight f
JOIN project_dw.dim_time t ON t.time_key = f.sched_dep_time_key
JOIN project_dw.dim_date d ON d.date_key = f.date_key
WHERE f.origin_airport_key <> -1
  AND f.route_key <> -1
GROUP BY t.hour_of_day, d.year, d.month;

-- ---------------------------------------------------------------------------
-- Smoke tests / acceptance checks.
-- ---------------------------------------------------------------------------
-- X1: the weather view must return rows with non-null join keys.
SELECT count(*) AS weather_rows,
       count(*) FILTER (WHERE iata_code IS NULL OR full_date IS NULL
                          OR hour_of_day IS NULL) AS bad_keys
FROM project_reporting.vw_weather_delay;

-- X2: bad cancelled rows must be zero; the five shares sum to 100 per season.
SELECT count(*) AS bad_cancelled
FROM project_dw.fact_flight
WHERE is_cancelled
  AND (dep_delay_min IS NOT NULL OR arr_delay_min IS NOT NULL);

SELECT season,
       carrier_pct + weather_pct + nas_pct + security_pct
         + late_aircraft_pct AS share_total
FROM project_reporting.vw_delay_cause_share;
