SET work_mem = '10GB';

-- Copy loads onto an unclogged table.
CREATE UNLOGGED TABLE trips_staging(
    ride_id text,
    rideable_type text,
    started_at text,
    ended_at text,
    start_station_name text,
    start_station_id text,
    end_station_name text,
    end_station_id text,
    start_lat text,
    start_lng text,
    end_lat text,
    end_lng text,
    member_casual text
);

-- Final Table with proper data types
CREATE TABLE trips(
    ride_id text,
    rideable_type text,
    started_at timestamp,
    ended_at timestamp,
    start_station_name text,
    start_station_id text,
    end_station_name text,
    end_station_id text,
    start_lat double precision,
    start_lng double precision,
    end_lat double precision,
    end_lng double precision,
    member_casual text
);

-- Keep track of every month/year that was loaded
CREATE TABLE load_log(
    file_name text PRIMARY KEY,
    csv_rows bigint,
    loaded_rows bigint,
    loaded_at timestamptz DEFAULT now()
);

-- Create table of hourly weather
CREATE TABLE weather_hourly (
    hour_local   timestamp PRIMARY KEY,
    temp_c       real,
    precip_mm    real,
    is_rain      boolean,
    is_snow_day  boolean,
    weather      text
);

SELECT * FROM trips
LIMIT 20;


-- Table for Analysis. Every station has a row for every hour of the day, given that they had at least 1 arrival or departure.
-- precip_mm tells how mm of rain there was at central park that hour. Also calculates shortfall for each station-hour.
CREATE TABLE trips_analysis (
    station_id   text,
    hour_local   timestamp,
    pickups      integer,
    returns      integer,
    shortfall_d  integer,
    weather      text,
    temp_c       real,
    precip_mm    real
);


-- Uses a procedure for memory purposes.
CREATE PROCEDURE load_trip_analysis(p_start timestamp, p_end timestamp)
LANGUAGE sql
AS $$
INSERT INTO trips_analysis

WITH events AS (
    SELECT start_station_id,
           date_trunc('hour', started_at) AS hour_local,
           started_at AS exact_time,
           1 AS delta
    FROM trips
    WHERE start_station_id IS NOT NULL AND
          started_at >= p_start AND started_at < p_end AND
          ended_at - started_at <= interval '24 hours'  -- removes extremely long rides
    UNION ALL
    SELECT end_station_id,
           date_trunc('hour', ended_at),
           ended_at,
           -1
    FROM trips
    WHERE end_station_id IS NOT NULL AND
          ended_at >= p_start and ended_at < p_end AND
          ended_at - started_at <= interval '24 hours'

),
running AS (
    SELECT start_station_id, hour_local, delta,
           SUM(delta) OVER (PARTITION BY start_station_id, hour_local
               ORDER BY exact_time, delta DESC
               ROWS UNBOUNDED PRECEDING) AS balance
    FROM events
),
per_hour AS (
    SELECT start_station_id,
           hour_local,
           SUM(CASE WHEN delta = 1 THEN 1 ELSE 0 END) AS n_pickups,
           SUM(CASE WHEN delta = -1 THEN 1 ELSE 0 END) AS n_returns,
           GREATEST(0, MAX(balance)) AS shortfall_D
    FROM running
    GROUP BY start_station_id, hour_local
)
SELECT p.start_station_id AS station_id,
       p.hour_local,
       p.n_pickups,
       p.n_returns,
       p.shortfall_d,
       w.weather,
       w.temp_c,
       w.precip_mm
FROM per_hour p
JOIN weather_hourly w ON p.hour_local = w.hour_local;
$$;

-- Load each year's data into trips_analysis
CALL load_trip_analysis('2022-01-01', '2023-01-01');
CALL load_trip_analysis('2023-01-01', '2024-01-01');
CALL load_trip_analysis('2024-01-01', '2025-01-01');
CALL load_trip_analysis('2025-01-01', '2026-01-01');
CALL load_trip_analysis('2026-01-01', '2026-12-01');

CREATE INDEX idx_trips_analysis_station_hour ON trips_analysis (station_id, hour_local);
CREATE INDEX idx_trips_analysis_hour_station ON trips_analysis (hour_local, station_id);
ANALYZE trips_analysis;


-- Add the rows where 0 pickups and 0 returns occurred.
INSERT INTO trips_analysis
       (station_id, hour_local, pickups, returns, shortfall_d, weather, temp_c, precip_mm)
WITH active AS (
    SELECT station_id,
           MIN(hour_local) AS first_hour,
           MAX(hour_local) AS last_hour
    FROM trips_analysis
    GROUP BY station_id
),
grid AS (
    SELECT a.station_id, gs.hour_local
    FROM active a
    CROSS JOIN LATERAL generate_series(
        GREATEST(a.first_hour, TIMESTAMP '2022-01-01 00:00'),
        LEAST(a.last_hour,     TIMESTAMP '2022-12-31 23:00'),
        INTERVAL '1 hour'
    ) AS gs(hour_local)
)
SELECT g.station_id, g.hour_local,
       0, 0, 0,
       w.weather, w.temp_c, w.precip_mm
FROM grid g
JOIN weather_hourly w
  ON w.hour_local = g.hour_local
WHERE NOT EXISTS (
    SELECT 1 FROM trips_analysis t
    WHERE t.station_id = g.station_id
      AND t.hour_local = g.hour_local
);


CREATE PROCEDURE fill_zero_hours(p_start timestamp, p_end timestamp)
LANGUAGE sql
AS $$
INSERT INTO trips_analysis
       (station_id, hour_local, pickups, returns, shortfall_d, weather, temp_c, precip_mm)
WITH active AS (
    SELECT station_id,
           MIN(hour_local) AS first_hour,
           MAX(hour_local) AS last_hour
    FROM trips_analysis
    GROUP BY station_id
),
grid AS (
    SELECT a.station_id, gs.hour_local
    FROM active a
    CROSS JOIN LATERAL generate_series(
        GREATEST(a.first_hour, p_start),
        LEAST(a.last_hour, p_end - INTERVAL '1 hour'),   -- p_end is exclusive
        INTERVAL '1 hour'
    ) AS gs(hour_local)
)
SELECT g.station_id, g.hour_local,
       0, 0, 0,
       w.weather, w.temp_c, w.precip_mm
FROM grid g
JOIN weather_hourly w
  ON w.hour_local = g.hour_local
WHERE NOT EXISTS (
    SELECT 1 FROM trips_analysis t
    WHERE t.station_id = g.station_id
      AND t.hour_local = g.hour_local
);
$$;

CALL fill_zero_hours('2023-01-01', '2024-01-01');
CALL fill_zero_hours('2024-01-01', '2025-01-01');
CALL fill_zero_hours('2025-01-01', '2026-01-01');
CALL fill_zero_hours('2026-01-01', '2026-12-01');


SELECT start_station_id, start_station_name, COUNT(*) AS trips
FROM trips
WHERE start_station_name ILIKE ANY (ARRAY[
      '%charging%', '%depot%', '%test%', '%lab%', '%warehouse%', '%shop%', '%facility%'])
GROUP BY 1, 2
ORDER BY trips DESC;






