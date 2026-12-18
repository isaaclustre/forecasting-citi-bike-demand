-- Create aggregate tables for fitting the models
CREATE TABLE train_agg AS
SELECT station_id,
       EXTRACT(isodow FROM hour_local)::int - 1 AS day_of_week,
       EXTRACT(hour   FROM hour_local)::int     AS hour,
       EXTRACT(month  FROM hour_local)::int     AS month,
       (weather = 'Rain')::int                  AS rain,
       COUNT(*)                                 AS n_hours,
       SUM(shortfall_d)                         AS sum_d,
       SUM(shortfall_d::bigint * shortfall_d)   AS sum_d2
FROM train_trip_analysis
GROUP BY station_id, day_of_week, hour, month, rain;


CREATE TABLE train_agg_gb AS
SELECT station_id,
       EXTRACT(isodow FROM hour_local)::int - 1 AS day_of_week,
       EXTRACT(hour   FROM hour_local)::int     AS hour,
       EXTRACT(month  FROM hour_local)::int     AS month,
       (weather = 'Rain')::int                  AS rain,
       shortfall_d,
       COUNT(*) AS n_hours
FROM train_trip_analysis
GROUP BY station_id, day_of_week, hour, month, rain, shortfall_d;


CREATE TABLE valid_agg AS
SELECT station_id,
       EXTRACT(isodow FROM hour_local)::int - 1 AS day_of_week,   -- 0 = Monday
       EXTRACT(hour   FROM hour_local)::int     AS hour,
       EXTRACT(month  FROM hour_local)::int     AS month,
       (weather = 'Rain')::int                  AS rain,
       shortfall_d,
       COUNT(*)                                 AS n_hours        -- the weight
FROM validate_trip_analysis
GROUP BY station_id, day_of_week, hour, month, rain, shortfall_d;


CREATE TABLE trainval_agg AS
SELECT t.station_id,
       EXTRACT(isodow FROM t.hour_local)::int - 1 AS day_of_week,
       EXTRACT(hour   FROM t.hour_local)::int AS hour,
       EXTRACT(month  FROM t.hour_local)::int AS month,
       (t.weather = 'Rain')::int AS rain,
       COUNT(*) AS n_hours,
       SUM(t.shortfall_d) AS sum_d,
       SUM(t.shortfall_d::bigint * t.shortfall_d) AS sum_d2
FROM trips_analysis t
WHERE t.hour_local < '2026-01-01'
  AND t.weather IN ('Clear', 'Rain')
  AND t.station_id IN (SELECT DISTINCT station_id FROM train_trip_analysis)
GROUP BY station_id, day_of_week, hour, month, rain;


CREATE TABLE test_agg AS
SELECT station_id,
       EXTRACT(isodow FROM hour_local)::int - 1 AS day_of_week,
       EXTRACT(hour   FROM hour_local)::int AS hour,
       EXTRACT(month  FROM hour_local)::int AS month,
       (weather = 'Rain')::int AS rain,
       shortfall_d,
       COUNT(*) AS n_hours
FROM test_trip_analysis
GROUP BY station_id, day_of_week, hour, month, rain, shortfall_d;