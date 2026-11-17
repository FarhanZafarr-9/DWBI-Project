-- Section 1: results table (re-runnable; each run replaces the previous results)
CREATE TABLE IF NOT EXISTS project_staging.dq_check_result (
    check_id BIGINT GENERATED ALWAYS AS IDENTITY,
    run_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    check_name VARCHAR(80) NOT NULL,
    severity VARCHAR(10) NOT NULL DEFAULT 'FAIL'
        CHECK (severity IN ('INFO', 'WARN', 'FAIL')),
    observed BIGINT NOT NULL,
    expected BIGINT,
    passed BOOLEAN NOT NULL,
    notes TEXT,
    CONSTRAINT pk_dq_check_result PRIMARY KEY (check_id)
);

TRUNCATE TABLE project_staging.dq_check_result;

-- Section 2: minimum volume checks (lab requires 100+ dimension rows, 10,000+ fact rows)
INSERT INTO project_staging.dq_check_result
    (check_name, severity, observed, expected, passed, notes)
SELECT 'dim_date volume', 'FAIL', count(*), 100,
       count(*) >= 100, 'Date dimension must cover 2025 and 2026'
FROM project_dw.dim_date
UNION ALL
SELECT 'dim_airport volume', 'FAIL', count(*), 100,
       count(*) >= 100, 'Airport seed has 2,036 rows'
FROM project_dw.dim_airport
UNION ALL
SELECT 'fact_flight volume', 'FAIL', count(*), 10000,
       count(*) >= 10000, '2025 alone has 7 million rows'
FROM project_dw.fact_flight
UNION ALL
SELECT 'fact_route_demand volume', 'FAIL', count(*), 10000,
       count(*) >= 10000, 'Requires T-100 data'
FROM project_dw.fact_route_demand
UNION ALL
SELECT 'fact_airport_weather volume', 'FAIL', count(*), 10000,
       count(*) >= 10000, '30 stations x 2025 observations'
FROM project_dw.fact_airport_weather
UNION ALL
SELECT 'fact_aircraft_route volume', 'FAIL', count(*), 10000,
       count(*) >= 10000, 'Factless fact is counted rows'
FROM project_dw.fact_aircraft_route;

-- Section 3: referential integrity - orphan facts must be zero
-- One CTE per fact computes all of its orphan counts; the INSERT below emits
-- all 19 named checks without dynamic SQL.
WITH flight AS (
    SELECT
        COALESCE(SUM(CASE WHEN d.date_key IS NULL THEN 1 ELSE 0 END), 0) AS date_key,
        COALESCE(SUM(CASE WHEN t.time_key IS NULL THEN 1 ELSE 0 END), 0) AS time_key,
        COALESCE(SUM(CASE WHEN a.airline_key IS NULL THEN 1 ELSE 0 END), 0) AS airline_key,
        COALESCE(SUM(CASE WHEN o.airport_key IS NULL THEN 1 ELSE 0 END), 0) AS origin_key,
        COALESCE(SUM(CASE WHEN x.airport_key IS NULL THEN 1 ELSE 0 END), 0) AS dest_key,
        COALESCE(SUM(CASE WHEN r.route_key IS NULL THEN 1 ELSE 0 END), 0) AS route_key,
        COALESCE(SUM(CASE WHEN c.aircraft_key IS NULL THEN 1 ELSE 0 END), 0) AS aircraft_key,
        COALESCE(SUM(CASE WHEN s.status_key IS NULL THEN 1 ELSE 0 END), 0) AS status_key
    FROM project_dw.fact_flight f
    LEFT JOIN project_dw.dim_date d ON d.date_key = f.date_key
    LEFT JOIN project_dw.dim_time t ON t.time_key = f.sched_dep_time_key
    LEFT JOIN project_dw.dim_airline a ON a.airline_key = f.airline_key
    LEFT JOIN project_dw.dim_airport o ON o.airport_key = f.origin_airport_key
    LEFT JOIN project_dw.dim_airport x ON x.airport_key = f.dest_airport_key
    LEFT JOIN project_dw.dim_route r ON r.route_key = f.route_key
    LEFT JOIN project_dw.dim_aircraft c ON c.aircraft_key = f.aircraft_key
    LEFT JOIN project_dw.dim_flight_status s ON s.status_key = f.status_key
),
demand AS (
    SELECT
        COALESCE(SUM(CASE WHEN d.date_key IS NULL THEN 1 ELSE 0 END), 0) AS date_key,
        COALESCE(SUM(CASE WHEN a.airline_key IS NULL THEN 1 ELSE 0 END), 0) AS airline_key,
        COALESCE(SUM(CASE WHEN r.route_key IS NULL THEN 1 ELSE 0 END), 0) AS route_key
    FROM project_dw.fact_route_demand f
    LEFT JOIN project_dw.dim_date d ON d.date_key = f.date_key
    LEFT JOIN project_dw.dim_airline a ON a.airline_key = f.airline_key
    LEFT JOIN project_dw.dim_route r ON r.route_key = f.route_key
),
weather AS (
    SELECT
        COALESCE(SUM(CASE WHEN d.date_key IS NULL THEN 1 ELSE 0 END), 0) AS date_key,
        COALESCE(SUM(CASE WHEN t.time_key IS NULL THEN 1 ELSE 0 END), 0) AS time_key,
        COALESCE(SUM(CASE WHEN a.airport_key IS NULL THEN 1 ELSE 0 END), 0) AS airport_key,
        COALESCE(SUM(CASE WHEN w.weather_condition_key IS NULL THEN 1 ELSE 0 END), 0) AS condition_key
    FROM project_dw.fact_airport_weather f
    LEFT JOIN project_dw.dim_date d ON d.date_key = f.date_key
    LEFT JOIN project_dw.dim_time t ON t.time_key = f.time_key
    LEFT JOIN project_dw.dim_airport a ON a.airport_key = f.airport_key
    LEFT JOIN project_dw.dim_weather_condition w
        ON w.weather_condition_key = f.weather_condition_key
),
aircraft_route AS (
    SELECT
        COALESCE(SUM(CASE WHEN d.date_key IS NULL THEN 1 ELSE 0 END), 0) AS date_key,
        COALESCE(SUM(CASE WHEN a.aircraft_key IS NULL THEN 1 ELSE 0 END), 0) AS aircraft_key,
        COALESCE(SUM(CASE WHEN r.route_key IS NULL THEN 1 ELSE 0 END), 0) AS route_key,
        COALESCE(SUM(CASE WHEN l.airline_key IS NULL THEN 1 ELSE 0 END), 0) AS airline_key
    FROM project_dw.fact_aircraft_route f
    LEFT JOIN project_dw.dim_date d ON d.date_key = f.date_key
    LEFT JOIN project_dw.dim_aircraft a ON a.aircraft_key = f.aircraft_key
    LEFT JOIN project_dw.dim_route r ON r.route_key = f.route_key
    LEFT JOIN project_dw.dim_airline l ON l.airline_key = f.airline_key
)
INSERT INTO project_staging.dq_check_result
    (check_name, severity, observed, expected, passed, notes)

SELECT 'orphan fact_flight.date_key', 'FAIL', date_key, 0, date_key = 0,
       'Fact rows without a matching dimension row' FROM flight
UNION ALL
SELECT 'orphan fact_flight.time_key', 'FAIL', time_key, 0, time_key = 0,
       'Fact rows without a matching dimension row' FROM flight
UNION ALL
SELECT 'orphan fact_flight.airline_key', 'FAIL', airline_key, 0, airline_key = 0,
       'Fact rows without a matching dimension row' FROM flight
UNION ALL
SELECT 'orphan fact_flight.origin_key', 'FAIL', origin_key, 0, origin_key = 0,
       'Fact rows without a matching dimension row' FROM flight
UNION ALL
SELECT 'orphan fact_flight.dest_key', 'FAIL', dest_key, 0, dest_key = 0,
       'Fact rows without a matching dimension row' FROM flight
UNION ALL
SELECT 'orphan fact_flight.route_key', 'FAIL', route_key, 0, route_key = 0,
       'Fact rows without a matching dimension row' FROM flight
UNION ALL
SELECT 'orphan fact_flight.aircraft_key', 'FAIL', aircraft_key, 0, aircraft_key = 0,
       'Fact rows without a matching dimension row' FROM flight
UNION ALL
SELECT 'orphan fact_flight.status_key', 'FAIL', status_key, 0, status_key = 0,
       'Fact rows without a matching dimension row' FROM flight
UNION ALL
SELECT 'orphan route_demand.date_key', 'FAIL', date_key, 0, date_key = 0,
       'Fact rows without a matching dimension row' FROM demand
UNION ALL
SELECT 'orphan route_demand.airline_key', 'FAIL', airline_key, 0, airline_key = 0,
       'Fact rows without a matching dimension row' FROM demand
UNION ALL
SELECT 'orphan route_demand.route_key', 'FAIL', route_key, 0, route_key = 0,
       'Fact rows without a matching dimension row' FROM demand
UNION ALL
SELECT 'orphan weather.date_key', 'FAIL', date_key, 0, date_key = 0,
       'Fact rows without a matching dimension row' FROM weather
UNION ALL
SELECT 'orphan weather.time_key', 'FAIL', time_key, 0, time_key = 0,
       'Fact rows without a matching dimension row' FROM weather
UNION ALL
SELECT 'orphan weather.airport_key', 'FAIL', airport_key, 0, airport_key = 0,
       'Fact rows without a matching dimension row' FROM weather
UNION ALL
SELECT 'orphan weather.condition_key', 'FAIL', condition_key, 0, condition_key = 0,
       'Fact rows without a matching dimension row' FROM weather
UNION ALL
SELECT 'orphan aircraft_route.date_key', 'FAIL', date_key, 0, date_key = 0,
       'Fact rows without a matching dimension row' FROM aircraft_route
UNION ALL
SELECT 'orphan aircraft_route.aircraft_key', 'FAIL', aircraft_key, 0, aircraft_key = 0,
       'Fact rows without a matching dimension row' FROM aircraft_route
UNION ALL
SELECT 'orphan aircraft_route.route_key', 'FAIL', route_key, 0, route_key = 0,
       'Fact rows without a matching dimension row' FROM aircraft_route
UNION ALL
SELECT 'orphan aircraft_route.airline_key', 'FAIL', airline_key, 0, airline_key = 0,
       'Fact rows without a matching dimension row' FROM aircraft_route;

-- Section 4: business rules
INSERT INTO project_staging.dq_check_result
    (check_name, severity, observed, expected, passed, notes)
SELECT 'cancelled flights with delay minutes', 'FAIL', count(*), 0,
       count(*) = 0, 'Cancelled flights must not carry delay measures'
FROM project_dw.fact_flight
WHERE is_cancelled
  AND (dep_delay_min IS NOT NULL OR arr_delay_min IS NOT NULL);

-- Guard against a vacuous pass above: if every delay measure is NULL the
-- cancelled-flight rule passes even though the numeric transform is broken.
INSERT INTO project_staging.dq_check_result
    (check_name, severity, observed, expected, passed, notes)
SELECT 'active flights missing dep_delay', 'FAIL', count(*), 0,
       count(*) = 0, 'Every non-cancelled flight must carry a departure delay value'
FROM project_dw.fact_flight
WHERE NOT is_cancelled AND dep_delay_min IS NULL;

INSERT INTO project_staging.dq_check_result
    (check_name, severity, observed, expected, passed, notes)
SELECT 'unknown member usage', 'INFO', count(*), NULL, TRUE,
       'Rows mapped to surrogate key -1; inspect if high'
FROM project_dw.fact_flight
WHERE airline_key = -1 OR origin_airport_key = -1
   OR dest_airport_key = -1 OR route_key = -1 OR aircraft_key = -1;

-- Section 5: reconciliation against the latest batch
DO $$
DECLARE
    b INT;
    n_staging BIGINT;
    n_fact BIGINT;
    d_staging BIGINT;
    d_fact BIGINT;
BEGIN
    SELECT max(batch_id) INTO b FROM project_staging.etl_batch;
    IF b IS NOT NULL THEN
        -- D1/D2: compare against the expected 25% sample, not the full clean table.
        SELECT count(*) INTO n_staging
        FROM project_staging.stg_flight_clean
        WHERE batch_id = b AND raw_id % 4 = 0;
        SELECT count(*) INTO n_fact
        FROM project_dw.fact_flight WHERE etl_batch_id = b;

        INSERT INTO project_staging.dq_check_result
            (check_name, severity, observed, expected, passed, notes)
        VALUES (
            'flight reconciliation batch ' || b, 'INFO', n_fact, n_staging,
            n_fact = n_staging,
            'Fact rows versus expected 25% sample of clean staging (raw_id % 4 = 0)'
        );

        -- G2: reconcile a measure, not just row counts. Distance is an additive
        -- measure that survives the deterministic sample, so totals must agree.
        SELECT coalesce(sum(distance_miles), 0) INTO d_staging
        FROM project_staging.stg_flight_clean
        WHERE batch_id = b AND raw_id % 4 = 0;
        SELECT coalesce(sum(distance_miles), 0) INTO d_fact
        FROM project_dw.fact_flight WHERE etl_batch_id = b;

        INSERT INTO project_staging.dq_check_result
            (check_name, severity, observed, expected, passed, notes)
        VALUES (
            'distance reconciliation batch ' || b, 'FAIL', d_fact, d_staging,
            d_fact = d_staging,
            'Sum of distance_miles: fact versus expected 25% sample of clean staging'
        );
    END IF;
END $$;

-- Inspect results with:
-- SELECT check_name, severity, observed, expected, passed, notes
-- FROM project_staging.dq_check_result ORDER BY passed, check_name;
