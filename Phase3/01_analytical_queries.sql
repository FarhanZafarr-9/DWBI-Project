-- Phase 3 / Lab 1 — analytical SQL queries for the 10 Phase 1 business questions.
-- Each query is read-only and ends with a short interpretation comment.
--
-- Run from the repo root:
--   psql -d aviation_dw -f Phase3/01_analytical_queries.sql
--
-- Population rules used throughout:
--   * fact_flight and fact_aircraft_route are a deterministic 25% sample
--     (raw_id % 4 = 0). Counts are labelled `sampled_*`; rates and averages are
--     valid estimates but raw counts must never be quoted as full volumes.
--   * fact_route_demand is a full load; passengers/seats are full measures.
--   * -1 Unknown members are filtered out of every result.
--   * YoY, where used, compares like-for-like months only (M1-M8).
--   * NOAA ends 2025-08-27, so weather analysis is 2025-only; no weather YoY.

-- ---------------------------------------------------------------------------
-- Q1. Monthly flight trend with growth, running total and 3-month moving average.
-- Tables: fact_flight, dim_date. Sample.
-- Interpretation: delay peaks in June-July; growth and cumulative columns show
-- the 20-month shape without quoting sampled counts as full volumes.
-- ---------------------------------------------------------------------------
WITH monthly AS (
    SELECT d.year,
           d.month,
           COUNT(*) AS sampled_flights,
           ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min,
           ROUND(AVG(f.arr_delay_min)::numeric, 2) AS avg_arr_delay_min
    FROM project_dw.fact_flight f
    JOIN project_dw.dim_date d ON d.date_key = f.date_key
    WHERE f.airline_key <> -1
      AND f.route_key <> -1
      AND f.origin_airport_key <> -1
      AND f.dest_airport_key <> -1
    GROUP BY d.year, d.month
)
SELECT year,
       month,
       sampled_flights,
       ROUND(100.0 * (sampled_flights - LAG(sampled_flights) OVER (ORDER BY year, month))
             / NULLIF(LAG(sampled_flights) OVER (ORDER BY year, month), 0), 2) AS mom_growth_pct,
       SUM(sampled_flights) OVER (ORDER BY year, month) AS cumulative_sampled_flights,
       ROUND(AVG(sampled_flights) OVER (ORDER BY year, month
             ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0) AS moving_avg_3m_flights,
       avg_dep_delay_min,
       avg_arr_delay_min
FROM monthly
ORDER BY year, month;

-- ---------------------------------------------------------------------------
-- Q2. Airline on-time ranking (RANK over completed flights).
-- Tables: fact_flight, dim_airline, dim_flight_status. Sample.
-- Interpretation: status is assigned on arrival delay >= 15 min in `07`;
-- cancelled/diverted flights are excluded from the on-time denominator.
-- ---------------------------------------------------------------------------
WITH airline AS (
    SELECT al.airline_name,
           COUNT(*) FILTER (WHERE NOT f.is_cancelled AND NOT f.is_diverted) AS completed_flights,
           COUNT(*) FILTER (WHERE fs.status_code = 'ON_TIME') AS on_time_flights,
           ROUND(AVG(f.arr_delay_min)::numeric, 2) AS avg_arr_delay_min
    FROM project_dw.fact_flight f
    JOIN project_dw.dim_airline al ON al.airline_key = f.airline_key
    JOIN project_dw.dim_flight_status fs ON fs.status_key = f.status_key
    WHERE f.airline_key <> -1
      AND f.route_key <> -1
    GROUP BY al.airline_name
    HAVING COUNT(*) FILTER (WHERE NOT f.is_cancelled AND NOT f.is_diverted) >= 1000
), scored AS (
    SELECT airline_name,
           completed_flights,
           on_time_flights,
           avg_arr_delay_min,
           ROUND(100.0 * on_time_flights / NULLIF(completed_flights, 0), 2) AS on_time_pct
    FROM airline
)
SELECT airline_name,
       completed_flights AS sampled_completed,
       on_time_flights AS sampled_on_time,
       on_time_pct,
       avg_arr_delay_min,
       RANK() OVER (ORDER BY on_time_pct DESC) AS on_time_rank
FROM scored
ORDER BY on_time_rank;

-- ---------------------------------------------------------------------------
-- Q3. Top 10 worst-delayed routes (Top-N with a minimum-flight filter).
-- Tables: fact_flight, dim_route. Sample.
-- Interpretation: routes below 100 sampled flights are excluded so a single
-- bad flight cannot top the ranking.
-- ---------------------------------------------------------------------------
SELECT r.route_name,
       r.origin_code,
       r.dest_code,
       COUNT(*) AS sampled_flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min,
       ROUND(100.0 * COUNT(*) FILTER (WHERE f.dep_delay_min >= 15)
             / NULLIF(COUNT(*), 0), 2) AS dep_delayed_pct
FROM project_dw.fact_flight f
JOIN project_dw.dim_route r ON r.route_key = f.route_key
WHERE f.route_key <> -1
  AND f.origin_airport_key <> -1
  AND f.dest_airport_key <> -1
  AND NOT f.is_cancelled
  AND NOT f.is_diverted
GROUP BY r.route_name, r.origin_code, r.dest_code
HAVING COUNT(*) >= 100
ORDER BY avg_dep_delay_min DESC
LIMIT 10;

-- ---------------------------------------------------------------------------
-- Q4. Five delay causes as a share of cause minutes by season.
-- Tables: fact_flight, dim_date. Sample.
-- Interpretation: cancelled/diverted rows are excluded because their cause
-- columns are NULL by rule. The five shares sum to 100% per season; the same
-- logic is published as project_reporting.vw_delay_cause_share.
-- ---------------------------------------------------------------------------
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
    SELECT season,
           carrier_min,
           weather_min,
           nas_min,
           security_min,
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
FROM total
ORDER BY season;

-- ---------------------------------------------------------------------------
-- Q5a. Scheduled departure hour with the worst delays.
-- Tables: fact_flight, dim_time. Sample.
-- Interpretation: use time_band / is_peak to group hours into a schedule story.
-- ---------------------------------------------------------------------------
SELECT t.hour_of_day,
       t.time_band,
       t.is_peak,
       COUNT(*) AS sampled_flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min,
       COUNT(*) FILTER (WHERE f.dep_delay_min >= 15) AS delayed_flights
FROM project_dw.fact_flight f
JOIN project_dw.dim_time t ON t.time_key = f.sched_dep_time_key
WHERE f.route_key <> -1
  AND f.origin_airport_key <> -1
  AND NOT f.is_cancelled
  AND NOT f.is_diverted
GROUP BY t.hour_of_day, t.time_band, t.is_peak
HAVING COUNT(*) >= 1000
ORDER BY avg_dep_delay_min DESC;

-- ---------------------------------------------------------------------------
-- Q5b. Weekday with the worst delays.
-- Tables: fact_flight, dim_date. Sample.
-- Interpretation: compares day_of_week and isolates weekend effect with is_weekend.
-- ---------------------------------------------------------------------------
SELECT d.day_of_week,
       d.is_weekend,
       COUNT(*) AS sampled_flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min,
       COUNT(*) FILTER (WHERE f.dep_delay_min >= 15) AS delayed_flights
FROM project_dw.fact_flight f
JOIN project_dw.dim_date d ON d.date_key = f.date_key
WHERE f.route_key <> -1
  AND f.origin_airport_key <> -1
  AND NOT f.is_cancelled
  AND NOT f.is_diverted
GROUP BY d.day_of_week, d.is_weekend
HAVING COUNT(*) >= 1000
ORDER BY avg_dep_delay_min DESC;

-- ---------------------------------------------------------------------------
-- Q6. Top 10 origin airports by cancellation rate.
-- Tables: fact_flight, dim_airport. Sample.
-- Interpretation: minimum 1,000 sampled flights; full airport demand is in
-- project_reporting.vw_airport_demand, not in this sampled count.
-- ---------------------------------------------------------------------------
SELECT a.iata_code,
       a.airport_name,
       a.state,
       COUNT(*) AS sampled_flights,
       COUNT(*) FILTER (WHERE f.is_cancelled) AS cancelled_flights,
       ROUND(100.0 * COUNT(*) FILTER (WHERE f.is_cancelled)
             / NULLIF(COUNT(*), 0), 2) AS cancellation_pct,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
FROM project_dw.fact_flight f
JOIN project_dw.dim_airport a ON a.airport_key = f.origin_airport_key
WHERE a.airport_key <> -1
  AND f.route_key <> -1
GROUP BY a.iata_code, a.airport_name, a.state
HAVING COUNT(*) >= 1000
ORDER BY cancellation_pct DESC
LIMIT 10;

-- ---------------------------------------------------------------------------
-- Q7. Weather condition versus delay (2025 only, local-hour join).
-- Tables: fact_airport_weather, fact_flight, dim_weather_condition, dim_date.
-- Interpretation: NOAA ends 2025-08-27, so there is no 2026 weather and no
-- weather YoY. Visibility and wind are averaged to support a scatter/box chart.
-- ---------------------------------------------------------------------------
SELECT wc.condition,
       COUNT(*) AS sampled_flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min,
       ROUND(AVG(w.visibility_m)::numeric, 0) AS avg_visibility_m,
       ROUND(AVG(w.wind_speed_ms)::numeric, 1) AS avg_wind_speed_ms,
       COUNT(*) FILTER (WHERE w.precipitation_mm > 0) AS flights_with_precip
FROM project_dw.fact_airport_weather w
JOIN project_dw.fact_flight f
  ON f.origin_airport_key = w.airport_key
 AND f.date_key = w.date_key
 AND f.sched_dep_time_key = w.time_key
JOIN project_dw.dim_weather_condition wc
  ON wc.weather_condition_key = w.weather_condition_key
JOIN project_dw.dim_date d ON d.date_key = w.date_key
WHERE d.full_date BETWEEN DATE '2025-01-01' AND DATE '2025-08-27'
  AND f.route_key <> -1
  AND f.origin_airport_key <> -1
  AND NOT f.is_cancelled
  AND NOT f.is_diverted
GROUP BY wc.condition
ORDER BY avg_dep_delay_min DESC;

-- ---------------------------------------------------------------------------
-- Q8. Top 10 routes by passenger volume and load factor.
-- Tables: fact_route_demand, dim_route. FULL T-100 load, not the flight sample.
-- Interpretation: no fare data exists, so passengers/seats stand in for the
-- handout's Revenue KPI. UNK-UNK is excluded from the ranking.
-- ---------------------------------------------------------------------------
SELECT r.route_name,
       r.origin_code,
       r.dest_code,
       SUM(q.passengers) AS passengers,
       SUM(q.seats) AS seats,
       SUM(q.departures_performed) AS departures,
       ROUND(100.0 * SUM(q.passengers) / NULLIF(SUM(q.seats), 0), 1) AS load_factor_pct
FROM project_dw.fact_route_demand q
JOIN project_dw.dim_route r ON r.route_key = q.route_key
WHERE q.route_key <> -1
GROUP BY r.route_name, r.origin_code, r.dest_code
HAVING SUM(q.passengers) > 0
ORDER BY passengers DESC
LIMIT 10;

-- ---------------------------------------------------------------------------
-- Q9. High demand / low reliability routes (cross-fact join, two grains).
-- Tables: fact_route_demand, fact_flight, dim_route, dim_date. Mixed:
-- demand is FULL, reliability is the 25% sample.
-- Interpretation: demand is monthly and flights are daily, so both CTEs reduce
-- to (year, month, route, airline) before joining through conformed dimensions.
-- Sort puts the busiest unreliable routes at the top: the improvement shortlist.
-- ---------------------------------------------------------------------------
WITH demand AS (
    SELECT d.year,
           d.month,
           q.route_key,
           q.airline_key,
           SUM(q.passengers) AS passengers,
           SUM(q.seats) AS seats,
           SUM(q.departures_performed) AS departures
    FROM project_dw.fact_route_demand q
    JOIN project_dw.dim_date d ON d.date_key = q.date_key
    WHERE q.route_key <> -1
    GROUP BY d.year, d.month, q.route_key, q.airline_key
), reliability AS (
    SELECT d.year,
           d.month,
           f.route_key,
           f.airline_key,
           COUNT(*) AS sampled_flights,
           COUNT(*) FILTER (WHERE NOT f.is_cancelled
                              AND NOT f.is_diverted
                              AND f.arr_delay_min < 15) AS on_time_flights,
           ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min
    FROM project_dw.fact_flight f
    JOIN project_dw.dim_date d ON d.date_key = f.date_key
    WHERE f.route_key <> -1
      AND f.airline_key <> -1
    GROUP BY d.year, d.month, f.route_key, f.airline_key
)
SELECT r.route_name,
       dm.year,
       dm.month,
       dm.passengers,
       dm.departures,
       ROUND(100.0 * dm.passengers / NULLIF(dm.seats, 0), 1) AS load_factor_pct,
       rl.sampled_flights,
       ROUND(100.0 * rl.on_time_flights / NULLIF(rl.sampled_flights, 0), 1) AS on_time_pct,
       rl.avg_dep_delay_min
FROM demand dm
JOIN reliability rl
  ON rl.year = dm.year
 AND rl.month = dm.month
 AND rl.route_key = dm.route_key
 AND rl.airline_key = dm.airline_key
JOIN project_dw.dim_route r ON r.route_key = dm.route_key
WHERE rl.sampled_flights >= 50
ORDER BY dm.passengers DESC, on_time_pct ASC
LIMIT 20;

-- ---------------------------------------------------------------------------
-- Q10a. Aircraft age band and manufacturer versus delay.
-- Tables: fact_flight, dim_aircraft. Sample.
-- Interpretation: age bands are computed from the single FAA snapshot, so this
-- is an association, not a SCD-history result. Minimum 500 sampled flights.
-- ---------------------------------------------------------------------------
SELECT ac.age_band,
       ac.manufacturer,
       COUNT(*) AS sampled_flights,
       ROUND(AVG(f.dep_delay_min)::numeric, 2) AS avg_dep_delay_min,
       ROUND(AVG(f.arr_delay_min)::numeric, 2) AS avg_arr_delay_min
FROM project_dw.fact_flight f
JOIN project_dw.dim_aircraft ac ON ac.aircraft_key = f.aircraft_key
WHERE ac.aircraft_key <> -1
  AND f.route_key <> -1
  AND NOT f.is_cancelled
  AND NOT f.is_diverted
GROUP BY ac.age_band, ac.manufacturer
HAVING COUNT(*) >= 500
ORDER BY avg_dep_delay_min DESC
LIMIT 20;

-- ---------------------------------------------------------------------------
-- Q10b. Distinct aircraft per route.
-- Tables: fact_aircraft_route, dim_route. Sample (factless fact).
-- Interpretation: a fleet-utilisation measure; counts are aircraft-route-days
-- from the 25% sample, so they are comparable across routes but not full totals.
-- ---------------------------------------------------------------------------
SELECT r.route_name,
       COUNT(DISTINCT ar.aircraft_key) AS distinct_aircraft,
       COUNT(*) AS sampled_aircraft_route_days
FROM project_dw.fact_aircraft_route ar
JOIN project_dw.dim_route r ON r.route_key = ar.route_key
WHERE ar.aircraft_key <> -1
  AND ar.route_key <> -1
GROUP BY r.route_name
ORDER BY distinct_aircraft DESC
LIMIT 10;
