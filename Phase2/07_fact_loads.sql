-- Section 0: resolve the latest batch once, without a DO variable.
-- Re-runnable: rows belonging to the latest ETL batch are deleted before reload.
DROP TABLE IF EXISTS pg_temp.fact_load_batch;
CREATE TEMP TABLE fact_load_batch AS
SELECT max(batch_id) AS batch_id
FROM project_staging.etl_batch
WHERE status IN ('RUNNING', 'SUCCESS');

-- Replaces the old RAISE EXCEPTION: fails here if no batch exists.
ALTER TABLE fact_load_batch ALTER COLUMN batch_id SET NOT NULL;

-- Section 1: fact_flight from clean staging.
\echo '07: loading fact_flight'

DELETE FROM project_dw.fact_flight
WHERE etl_batch_id = (SELECT batch_id FROM fact_load_batch);

INSERT INTO project_dw.fact_flight (
    date_key, sched_dep_time_key, airline_key, origin_airport_key,
    dest_airport_key, route_key, aircraft_key, status_key, flight_number,
    dep_delay_min, arr_delay_min, carrier_delay_min, weather_delay_min,
    nas_delay_min, security_delay_min, late_aircraft_delay_min,
    taxi_out_min, taxi_in_min, air_time_min, distance_miles,
    is_cancelled, is_diverted, flight_count, etl_batch_id
)
SELECT to_char(s.flight_date, 'YYYYMMDD')::int,
       coalesce(tm.time_key, -1),
       coalesce(al.airline_key, -1),
       coalesce(oa.airport_key, -1),
       coalesce(da.airport_key, -1),
       coalesce(rt.route_key, -1),
       coalesce(ac.aircraft_key, acn.aircraft_key, -1),
       coalesce(st.status_key, -1),
       s.flight_number,
       CASE WHEN s.is_cancelled THEN NULL ELSE s.dep_delay_min END,
       CASE WHEN s.is_cancelled THEN NULL ELSE s.arr_delay_min END,
       CASE WHEN s.is_cancelled THEN NULL ELSE s.carrier_delay_min END,
       CASE WHEN s.is_cancelled THEN NULL ELSE s.weather_delay_min END,
       CASE WHEN s.is_cancelled THEN NULL ELSE s.nas_delay_min END,
       CASE WHEN s.is_cancelled THEN NULL ELSE s.security_delay_min END,
       CASE WHEN s.is_cancelled THEN NULL ELSE s.late_aircraft_delay_min END,
       s.taxi_out_min, s.taxi_in_min,
       s.air_time_min, s.distance_miles,
       s.is_cancelled, s.is_diverted, 1, (SELECT batch_id FROM fact_load_batch)
FROM project_staging.stg_flight_clean s
LEFT JOIN project_dw.dim_time tm
       ON tm.hour_of_day = s.sched_dep_hour
LEFT JOIN project_dw.dim_airline al
       ON al.carrier_code = s.carrier_code
LEFT JOIN project_dw.dim_airport oa
       ON oa.iata_code = s.origin_code
LEFT JOIN project_dw.dim_airport da
       ON da.iata_code = s.dest_code
LEFT JOIN project_dw.dim_route rt
       ON rt.origin_code = s.origin_code AND rt.dest_code = s.dest_code
LEFT JOIN project_dw.dim_aircraft ac
       ON ac.tail_number = s.tail_number AND ac.is_current
LEFT JOIN project_dw.dim_aircraft acn
       ON acn.tail_number = 'N' || s.tail_number AND acn.is_current
LEFT JOIN project_dw.dim_flight_status st
       ON st.status_code = CASE WHEN s.is_cancelled THEN 'CANCELLED'
                                WHEN s.is_diverted THEN 'DIVERTED'
                                WHEN s.arr_delay_min >= 15 THEN 'DELAYED'
                                ELSE 'ON_TIME' END
-- D1: deterministic 25% sample (1 in 4 rows) to stay inside local disk limits.
WHERE s.batch_id = (SELECT batch_id FROM fact_load_batch)
  AND s.raw_id % 4 = 0;

-- Section 2: fact_route_demand from clean staging.
\echo '07: loading fact_route_demand'

DELETE FROM project_dw.fact_route_demand
WHERE etl_batch_id = (SELECT batch_id FROM fact_load_batch);

INSERT INTO project_dw.fact_route_demand (
    date_key, airline_key, route_key,
    passengers, seats, departures_performed, etl_batch_id
)
-- T-100 can report the same carrier-route-month more than once; sum the
-- measures before insert so the unique grain is never violated.
SELECT x.date_key, x.airline_key, x.route_key,
       sum(x.passengers), sum(x.seats), sum(x.departures_performed),
       (SELECT batch_id FROM fact_load_batch)
FROM (
    SELECT to_char(s.month_start_date, 'YYYYMMDD')::int AS date_key,
           coalesce(al.airline_key, -1) AS airline_key,
           coalesce(rt.route_key, -1) AS route_key,
           s.passengers, s.seats, s.departures_performed
    FROM project_staging.stg_route_demand_clean s
    LEFT JOIN project_dw.dim_airline al ON al.carrier_code = s.carrier_code
    LEFT JOIN project_dw.dim_route rt
           ON rt.origin_code = s.origin_code AND rt.dest_code = s.dest_code
    WHERE s.batch_id = (SELECT batch_id FROM fact_load_batch)
) x
GROUP BY x.date_key, x.airline_key, x.route_key;

-- Section 3: fact_airport_weather from clean staging.
\echo '07: loading fact_airport_weather'

DELETE FROM project_dw.fact_airport_weather
WHERE etl_batch_id = (SELECT batch_id FROM fact_load_batch);

-- D4: observations are converted to airport local time in ETL.
-- A station can report more than once per hour; average the measures
-- before insert so the unique grain is never violated.
INSERT INTO project_dw.fact_airport_weather (
    date_key, time_key, airport_key, weather_condition_key,
    temperature_c, visibility_m, wind_speed_ms, precipitation_mm, etl_batch_id
)
SELECT x.date_key, x.time_key, x.airport_key,
       min(x.weather_condition_key),
       avg(x.temperature_c), avg(x.visibility_m),
       avg(x.wind_speed_ms), avg(x.precipitation_mm),
       (SELECT batch_id FROM fact_load_batch)
FROM (
    SELECT to_char(s.observation_local::date, 'YYYYMMDD')::int AS date_key,
           extract(hour FROM s.observation_local)::smallint AS time_key,
           coalesce(ap.airport_key, -1) AS airport_key,
           coalesce(wc.weather_condition_key, -1) AS weather_condition_key,
           s.temperature_c, s.visibility_m, s.wind_speed_ms, s.precipitation_mm
    FROM project_staging.stg_weather_clean s
    LEFT JOIN project_dw.dim_airport ap ON ap.icao_code = s.icao_code
    LEFT JOIN project_dw.dim_weather_condition wc
           ON wc.condition_code = s.condition_code
    WHERE s.batch_id = (SELECT batch_id FROM fact_load_batch)
      -- Local conversion can push 2025-01-01 00:xx UTC back to 2024-12-31.
      -- Keep only dates covered by dim_date so the FK check passes.
      AND s.observation_local IS NOT NULL
      AND s.observation_local::date BETWEEN DATE '2025-01-01' AND DATE '2026-08-31'
) x
GROUP BY x.date_key, x.time_key, x.airport_key;

-- Section 4: fact_aircraft_route from clean staging.
\echo '07: loading fact_aircraft_route'

DELETE FROM project_dw.fact_aircraft_route
WHERE etl_batch_id = (SELECT batch_id FROM fact_load_batch);

INSERT INTO project_dw.fact_aircraft_route (
    date_key, aircraft_key, route_key, airline_key, etl_batch_id
)
SELECT DISTINCT
       to_char(s.flight_date, 'YYYYMMDD')::int,
       coalesce(ac.aircraft_key, acn.aircraft_key, -1),
       coalesce(rt.route_key, -1),
       coalesce(al.airline_key, -1),
       (SELECT batch_id FROM fact_load_batch)
FROM project_staging.stg_flight_clean s
LEFT JOIN project_dw.dim_aircraft ac
       ON ac.tail_number = s.tail_number AND ac.is_current
LEFT JOIN project_dw.dim_aircraft acn
       ON acn.tail_number = 'N' || s.tail_number AND acn.is_current
LEFT JOIN project_dw.dim_route rt
       ON rt.origin_code = s.origin_code AND rt.dest_code = s.dest_code
LEFT JOIN project_dw.dim_airline al ON al.carrier_code = s.carrier_code
WHERE s.batch_id = (SELECT batch_id FROM fact_load_batch)
  AND s.raw_id % 4 = 0
ON CONFLICT (date_key, aircraft_key, route_key, airline_key) DO NOTHING;

-- Section 5: audit log. Each fact deletes then reloads its batch, so the logged
-- count is exactly the number of rows written by this run.
\echo '07: writing audit log'

INSERT INTO project_staging.etl_run_log
    (batch_id, step_name, target_table, rows_inserted, status, finished_at)
SELECT (SELECT batch_id FROM fact_load_batch), 'load fact_flight', 'project_dw.fact_flight', count(*), 'SUCCESS', now()
FROM project_dw.fact_flight
WHERE etl_batch_id = (SELECT batch_id FROM fact_load_batch)
UNION ALL
SELECT (SELECT batch_id FROM fact_load_batch), 'load fact_route_demand', 'project_dw.fact_route_demand', count(*), 'SUCCESS', now()
FROM project_dw.fact_route_demand
WHERE etl_batch_id = (SELECT batch_id FROM fact_load_batch)
UNION ALL
SELECT (SELECT batch_id FROM fact_load_batch), 'load fact_airport_weather', 'project_dw.fact_airport_weather', count(*), 'SUCCESS', now()
FROM project_dw.fact_airport_weather
WHERE etl_batch_id = (SELECT batch_id FROM fact_load_batch)
UNION ALL
SELECT (SELECT batch_id FROM fact_load_batch), 'load fact_aircraft_route', 'project_dw.fact_aircraft_route', count(*), 'SUCCESS', now()
FROM project_dw.fact_aircraft_route
WHERE etl_batch_id = (SELECT batch_id FROM fact_load_batch);

DROP TABLE IF EXISTS pg_temp.fact_load_batch;

\echo '07: complete'
