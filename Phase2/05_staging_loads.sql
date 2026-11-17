-- Section 0: how to run
-- Run order: 00 -> 01 -> 02 -> 03 -> 04 -> Python -> 05 -> 06 -> 07 -> 08 -> 09 -> (99 to reset)
-- Prerequisite: python Phase2/etl_python/05_prepare_staging.py --batch-id 1
-- This file uses psql \copy (client-side), so run it with psql, not pgAdmin:
--   psql -d aviation_dw -f Phase2/05_staging_loads.sql
-- Run psql from the repo root; the CSV paths below are relative to it.
-- psql does not substitute variables inside \copy arguments, so no -v data_dir is used.
-- Batch 1 is the full 2025 + 2026 load; use another id for a later run.
-- Re-run safety: raw staging is truncated with RESTART IDENTITY before \copy,
-- and each downstream load deletes its own batch rows first. Running the whole
-- sequence twice is therefore idempotent and preserves the raw_id % 4 sample.

-- Section 1: ETL batch
INSERT INTO project_staging.etl_batch (batch_id, notes)
OVERRIDING SYSTEM VALUE
VALUES (1, 'Full load of 2025 and 2026 sources')
ON CONFLICT (batch_id) DO NOTHING;

-- Section 2: raw files -> raw staging (flat CSVs from 05_prepare_staging.py)
-- Re-runnable: clear raw staging first, otherwise \copy appends and a second
-- run doubles every downstream count. RESTART IDENTITY keeps raw_id stable so
-- the deterministic raw_id % 4 sample selects the same rows on every run.
TRUNCATE TABLE project_staging.stg_flight_raw          RESTART IDENTITY;
TRUNCATE TABLE project_staging.stg_route_demand_raw    RESTART IDENTITY;
TRUNCATE TABLE project_staging.stg_weather_raw         RESTART IDENTITY;
TRUNCATE TABLE project_staging.stg_faa_master_raw      RESTART IDENTITY;
TRUNCATE TABLE project_staging.stg_faa_acftref_raw     RESTART IDENTITY;
TRUNCATE TABLE project_staging.stg_airport_raw         RESTART IDENTITY;
TRUNCATE TABLE project_staging.stg_airline_raw         RESTART IDENTITY;
TRUNCATE TABLE project_staging.stg_holiday_raw         RESTART IDENTITY;
TRUNCATE TABLE project_staging.stg_rejected_rows       RESTART IDENTITY;

\copy project_staging.stg_flight_raw (batch_id, source_file, flight_date, reporting_airline, tail_number, flight_number, origin, dest, crs_dep_time, dep_delay, taxi_out, taxi_in, arr_delay, cancelled, cancellation_code, diverted, air_time, distance, carrier_delay, weather_delay, nas_delay, security_delay, late_aircraft_delay) FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_flight_raw.csv WITH (FORMAT csv, HEADER true)

\copy project_staging.stg_route_demand_raw (batch_id, source_file, year, month, unique_carrier, origin, dest, passengers, seats, departures_performed, service_class) FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_route_demand_raw.csv WITH (FORMAT csv, HEADER true)

\copy project_staging.stg_weather_raw (batch_id, source_file, icao_code, observation_ts, tmp, vis, wnd, aa1, mw1, aw1) FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_weather_raw.csv WITH (FORMAT csv, HEADER true)

\copy project_staging.stg_faa_master_raw (batch_id, source_file, n_number, mfr_mdl_code, year_mfr, type_engine) FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_faa_master_raw.csv WITH (FORMAT csv, HEADER true)

\copy project_staging.stg_faa_acftref_raw (batch_id, source_file, code, mfr, model) FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_faa_acftref_raw.csv WITH (FORMAT csv, HEADER true)

\copy project_staging.stg_airport_raw (batch_id, source_file, iata_code, icao_code, airport_name, city, state, region, latitude, longitude, elevation_ft, airport_type, time_zone) FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_airport_raw.csv WITH (FORMAT csv, HEADER true)

\copy project_staging.stg_airline_raw (batch_id, source_file, carrier_code, airline_name) FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_airline_raw.csv WITH (FORMAT csv, HEADER true)

\copy project_staging.stg_holiday_raw (batch_id, source_file, holiday_date, holiday_name) FROM ./Phase1/02_Data_Pack/data/cleaned_data/stg_holiday_raw.csv WITH (FORMAT csv, HEADER true)

-- Section 3: rejected flight rows (missing key fields or malformed date)
INSERT INTO project_staging.stg_rejected_rows
    (batch_id, source_table, source_row_id, reject_reason, row_data)
SELECT r.batch_id, 'stg_flight_raw', r.raw_id,
       'missing key field or malformed flight date', to_jsonb(r)
FROM project_staging.stg_flight_raw r
WHERE btrim(r.flight_date) !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
   OR nullif(btrim(r.reporting_airline), '') IS NULL
   OR nullif(btrim(r.origin), '') IS NULL
   OR nullif(btrim(r.dest), '') IS NULL;

-- Section 4: raw -> clean staging (typed, standardized)
TRUNCATE TABLE project_staging.stg_flight_clean;

-- Trim once, standardize codes, then cast. The regex guards stay so malformed
-- numeric text becomes NULL instead of failing the load.
WITH src AS (
    SELECT raw_id, batch_id,
           btrim(flight_date) AS flight_date,
           upper(btrim(reporting_airline)) AS carrier_code,
           upper(nullif(btrim(tail_number), '')) AS tail_number,
           upper(nullif(btrim(flight_number), '')) AS flight_number,
           upper(btrim(origin)) AS origin_code,
           upper(btrim(dest)) AS dest_code,
           btrim(crs_dep_time) AS crs_dep_time,
           btrim(dep_delay) AS dep_delay,
           btrim(arr_delay) AS arr_delay,
           btrim(carrier_delay) AS carrier_delay,
           btrim(weather_delay) AS weather_delay,
           btrim(nas_delay) AS nas_delay,
           btrim(security_delay) AS security_delay,
           btrim(late_aircraft_delay) AS late_aircraft_delay,
           btrim(taxi_out) AS taxi_out,
           btrim(taxi_in) AS taxi_in,
           btrim(air_time) AS air_time,
           btrim(distance) AS distance,
           btrim(cancelled) AS cancelled,
           btrim(diverted) AS diverted,
           btrim(cancellation_code) AS cancellation_code
    FROM project_staging.stg_flight_raw
)
INSERT INTO project_staging.stg_flight_clean (
    raw_id, batch_id, flight_date, carrier_code, tail_number, flight_number,
    origin_code, dest_code, sched_dep_hour, dep_delay_min, arr_delay_min,
    carrier_delay_min, weather_delay_min, nas_delay_min, security_delay_min,
    late_aircraft_delay_min, taxi_out_min, taxi_in_min, air_time_min,
    distance_miles, is_cancelled, is_diverted, cancellation_code
)
SELECT raw_id, batch_id,
       flight_date::date,
       carrier_code::varchar(3),
       tail_number::varchar(10),
       flight_number::varchar(6),
       origin_code::char(3),
       dest_code::char(3),
       CASE WHEN crs_dep_time ~ '^[0-9]{1,4}$'
            THEN (lpad(crs_dep_time, 4, '0')::int / 100)::smallint END,
       -- BTS exports numerics as '0.00' / '-3.00'; accept decimals and round
       -- to whole minutes/miles.
       CASE WHEN dep_delay ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(dep_delay::numeric)::smallint END,
       CASE WHEN arr_delay ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(arr_delay::numeric)::smallint END,
       CASE WHEN carrier_delay ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(carrier_delay::numeric)::smallint END,
       CASE WHEN weather_delay ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(weather_delay::numeric)::smallint END,
       CASE WHEN nas_delay ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(nas_delay::numeric)::smallint END,
       CASE WHEN security_delay ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(security_delay::numeric)::smallint END,
       CASE WHEN late_aircraft_delay ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(late_aircraft_delay::numeric)::smallint END,
       CASE WHEN taxi_out ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(taxi_out::numeric)::smallint END,
       CASE WHEN taxi_in ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(taxi_in::numeric)::smallint END,
       CASE WHEN air_time ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(air_time::numeric)::smallint END,
       CASE WHEN distance ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(distance::numeric)::int END,
       coalesce(nullif(cancelled, '')::numeric, 0) = 1,
       coalesce(nullif(diverted, '')::numeric, 0) = 1,
       nullif(cancellation_code, '')::char(1)
FROM src
WHERE flight_date ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
  AND carrier_code <> ''
  AND origin_code <> ''
  AND dest_code <> '';

TRUNCATE TABLE project_staging.stg_route_demand_clean;

WITH src AS (
    SELECT raw_id, batch_id,
           btrim(year) AS year_txt,
           btrim(month) AS month_txt,
           upper(btrim(unique_carrier)) AS carrier_code,
           upper(btrim(origin)) AS origin_code,
           upper(btrim(dest)) AS dest_code,
           btrim(passengers) AS passengers,
           btrim(seats) AS seats,
           btrim(departures_performed) AS departures_performed,
           btrim(service_class) AS service_class
    FROM project_staging.stg_route_demand_raw
)
INSERT INTO project_staging.stg_route_demand_clean (
    raw_id, batch_id, month_start_date, carrier_code, origin_code,
    dest_code, passengers, seats, departures_performed
)
SELECT raw_id, batch_id,
       make_date(year_txt::int, month_txt::int, 1),
       carrier_code::varchar(3),
       origin_code::char(3),
       dest_code::char(3),
       CASE WHEN passengers ~ '^[0-9]+(\.[0-9]+)?$' THEN passengers::numeric::int END,
       CASE WHEN seats ~ '^[0-9]+(\.[0-9]+)?$' THEN seats::numeric::int END,
       CASE WHEN departures_performed ~ '^[0-9]+(\.[0-9]+)?$' THEN departures_performed::numeric::int END
FROM src
WHERE year_txt ~ '^[0-9]{4}$'
  AND month_txt ~ '^[0-9]{1,2}$'
  AND month_txt::int BETWEEN 1 AND 12
  AND carrier_code <> ''
  AND origin_code <> ''
  AND dest_code <> ''
  -- T-100 reports the same route once per service class; F carries the
  -- passenger/seat totals. Loading all classes would overwrite the fact row
  -- with arbitrary smaller values because of ON CONFLICT DO UPDATE.
  AND service_class = 'F';

TRUNCATE TABLE project_staging.stg_weather_clean;

WITH src AS (
    SELECT r.raw_id, r.batch_id,
           btrim(r.icao_code) AS icao_code,
           btrim(r.observation_ts) AS observation_ts,
           btrim(ar.time_zone) AS time_zone,
           split_part(r.tmp, ',', 1) AS tmp_c,
           split_part(r.vis, ',', 1) AS vis_c,
           split_part(r.wnd, ',', 4) AS wnd_c,
           split_part(r.aa1, ',', 3) AS aa1_c,
           btrim(r.aw1) AS aw1,
           btrim(r.mw1) AS mw1
    FROM project_staging.stg_weather_raw r
    LEFT JOIN project_staging.stg_airport_raw ar
           ON ar.icao_code = btrim(r.icao_code)
    WHERE nullif(btrim(r.icao_code), '') IS NOT NULL
      AND btrim(r.observation_ts) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}'
)
INSERT INTO project_staging.stg_weather_clean (
    raw_id, batch_id, icao_code, observation_utc, observation_local, temperature_c,
    visibility_m, wind_speed_ms, precipitation_mm, condition_code
)
SELECT raw_id, batch_id,
       icao_code::varchar(4),
       observation_ts::timestamp,
       -- D4: convert UTC observation to airport local time during ETL.
       CASE WHEN nullif(time_zone, '') ~ '^[A-Za-z_]+(/[A-Za-z_]+)+$'
            THEN (observation_ts::timestamp AT TIME ZONE 'UTC')
                 AT TIME ZONE time_zone
            ELSE observation_ts::timestamp END,
       CASE WHEN tmp_c ~ '^[+-]?[0-9]+$' THEN tmp_c::numeric / 10 END,
       CASE WHEN vis_c ~ '^[0-9]+$' THEN vis_c::int END,
       CASE WHEN wnd_c ~ '^[0-9]+$' THEN wnd_c::numeric / 10 END,
       CASE WHEN aa1_c ~ '^[+-]?[0-9]+$' THEN aa1_c::numeric / 10 END,
       CASE WHEN nullif(aw1, '') IS NOT NULL
                 OR nullif(mw1, '') IS NOT NULL THEN 'PRECIP' ELSE 'CLEAR' END
FROM src;

TRUNCATE TABLE project_staging.stg_aircraft_clean;

-- FAA N-NUMBER omits the N prefix; add it so it matches On-Time tail numbers.
WITH src AS (
    SELECT m.raw_id, m.batch_id,
           upper(btrim(m.n_number)) AS n_number,
           btrim(a.mfr) AS mfr,
           btrim(a.model) AS model,
           btrim(m.type_engine) AS type_engine,
           btrim(m.year_mfr) AS year_mfr,
           btrim(a.code) AS acftref_code,
           btrim(m.mfr_mdl_code) AS mfr_mdl_code
    FROM project_staging.stg_faa_master_raw m
    LEFT JOIN project_staging.stg_faa_acftref_raw a
           ON btrim(a.code) = btrim(m.mfr_mdl_code)
    WHERE nullif(btrim(m.n_number), '') IS NOT NULL
)
INSERT INTO project_staging.stg_aircraft_clean (
    raw_id, batch_id, tail_number, manufacturer, model, engine_type, year_built
)
SELECT raw_id, batch_id,
       ('N' || n_number)::varchar(10),
       nullif(mfr, '')::varchar(60),
       nullif(model, '')::varchar(60),
       nullif(type_engine, '')::varchar(30),
       CASE WHEN year_mfr ~ '^[0-9]{4}$' THEN year_mfr::smallint END
FROM src;

TRUNCATE TABLE project_staging.stg_airport_clean;

WITH src AS (
    SELECT raw_id, batch_id,
           upper(btrim(iata_code)) AS iata_code,
           upper(nullif(btrim(icao_code), '')) AS icao_code,
           btrim(airport_name) AS airport_name,
           btrim(city) AS city,
           btrim(state) AS state,
           btrim(region) AS region,
           btrim(latitude) AS latitude,
           btrim(longitude) AS longitude,
           btrim(elevation_ft) AS elevation_ft,
           btrim(airport_type) AS airport_type,
           btrim(time_zone) AS time_zone
    FROM project_staging.stg_airport_raw
)
INSERT INTO project_staging.stg_airport_clean (
    raw_id, batch_id, iata_code, icao_code, airport_name, city, state, region,
    latitude, longitude, elevation_ft, airport_type, time_zone
)
SELECT raw_id, batch_id,
       iata_code::char(3),
       icao_code::varchar(4),
       airport_name::varchar(120),
       nullif(city, '')::varchar(80),
       coalesce(nullif(state, '')::char(2), 'XX'),
       coalesce(nullif(region, '')::varchar(10), 'Unknown'),
       CASE WHEN latitude ~ '^-?[0-9]+(\.[0-9]+)?$' THEN latitude::numeric(9,6) END,
       CASE WHEN longitude ~ '^-?[0-9]+(\.[0-9]+)?$' THEN longitude::numeric(9,6) END,
       CASE WHEN elevation_ft ~ '^-?[0-9]+(\.[0-9]+)?$' THEN round(elevation_ft::numeric)::int END,
       nullif(airport_type, '')::varchar(20),
       coalesce(nullif(time_zone, '')::varchar(40), 'Unknown')
FROM src
WHERE length(iata_code) = 3
  AND airport_name <> '';

TRUNCATE TABLE project_staging.stg_airline_clean;

WITH src AS (
    SELECT raw_id, batch_id,
           upper(btrim(carrier_code)) AS carrier_code,
           btrim(airline_name) AS airline_name
    FROM project_staging.stg_airline_raw
)
INSERT INTO project_staging.stg_airline_clean (raw_id, batch_id, carrier_code, airline_name)
SELECT raw_id, batch_id,
       carrier_code::varchar(3),
       nullif(airline_name, '')::varchar(80)
FROM src
WHERE length(carrier_code) BETWEEN 2 AND 3;

TRUNCATE TABLE project_staging.stg_holiday_clean;

WITH src AS (
    SELECT raw_id, batch_id,
           btrim(holiday_date) AS holiday_date,
           btrim(holiday_name) AS holiday_name
    FROM project_staging.stg_holiday_raw
)
INSERT INTO project_staging.stg_holiday_clean (raw_id, batch_id, holiday_date, holiday_name)
SELECT raw_id, batch_id,
       holiday_date::date,
       holiday_name::varchar(40)
FROM src
WHERE holiday_date ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
  AND holiday_name <> '';

-- Section 5: audit log and close the batch.
-- Reconciliation for the flight stream: rows read (raw) = rows inserted (clean)
-- + rows rejected (quarantine). Other streams reject no rows in this load.
WITH b AS (SELECT max(batch_id) AS id FROM project_staging.etl_batch)
INSERT INTO project_staging.etl_run_log
    (batch_id, step_name, source_table, target_table,
     rows_read, rows_inserted, rows_rejected, status, finished_at)
SELECT b.id, 'load stg_flight_clean',
       'project_staging.stg_flight_raw', 'project_staging.stg_flight_clean',
       (SELECT count(*) FROM project_staging.stg_flight_raw r WHERE r.batch_id = b.id),
       (SELECT count(*) FROM project_staging.stg_flight_clean c WHERE c.batch_id = b.id),
       (SELECT count(*) FROM project_staging.stg_rejected_rows x
        WHERE x.batch_id = b.id AND x.source_table = 'stg_flight_raw'),
       'SUCCESS', now()
FROM b
UNION ALL
SELECT b.id, 'load stg_route_demand_clean',
       'project_staging.stg_route_demand_raw', 'project_staging.stg_route_demand_clean',
       (SELECT count(*) FROM project_staging.stg_route_demand_raw r WHERE r.batch_id = b.id),
       (SELECT count(*) FROM project_staging.stg_route_demand_clean c WHERE c.batch_id = b.id),
       NULL, 'SUCCESS', now() FROM b
UNION ALL
SELECT b.id, 'load stg_weather_clean',
       'project_staging.stg_weather_raw', 'project_staging.stg_weather_clean',
       (SELECT count(*) FROM project_staging.stg_weather_raw r WHERE r.batch_id = b.id),
       (SELECT count(*) FROM project_staging.stg_weather_clean c WHERE c.batch_id = b.id),
       NULL, 'SUCCESS', now() FROM b
UNION ALL
SELECT b.id, 'load stg_aircraft_clean',
       'project_staging.stg_faa_master_raw', 'project_staging.stg_aircraft_clean',
       (SELECT count(*) FROM project_staging.stg_faa_master_raw r WHERE r.batch_id = b.id),
       (SELECT count(*) FROM project_staging.stg_aircraft_clean c WHERE c.batch_id = b.id),
       NULL, 'SUCCESS', now() FROM b
UNION ALL
SELECT b.id, 'load stg_airport_clean',
       'project_staging.stg_airport_raw', 'project_staging.stg_airport_clean',
       (SELECT count(*) FROM project_staging.stg_airport_raw r WHERE r.batch_id = b.id),
       (SELECT count(*) FROM project_staging.stg_airport_clean c WHERE c.batch_id = b.id),
       NULL, 'SUCCESS', now() FROM b
UNION ALL
SELECT b.id, 'load stg_airline_clean',
       'project_staging.stg_airline_raw', 'project_staging.stg_airline_clean',
       (SELECT count(*) FROM project_staging.stg_airline_raw r WHERE r.batch_id = b.id),
       (SELECT count(*) FROM project_staging.stg_airline_clean c WHERE c.batch_id = b.id),
       NULL, 'SUCCESS', now() FROM b
UNION ALL
SELECT b.id, 'load stg_holiday_clean',
       'project_staging.stg_holiday_raw', 'project_staging.stg_holiday_clean',
       (SELECT count(*) FROM project_staging.stg_holiday_raw r WHERE r.batch_id = b.id),
       (SELECT count(*) FROM project_staging.stg_holiday_clean c WHERE c.batch_id = b.id),
       NULL, 'SUCCESS', now() FROM b;

UPDATE project_staging.etl_batch
SET finished_at = now(), status = 'SUCCESS'
WHERE batch_id = (SELECT max(batch_id) FROM project_staging.etl_batch);
