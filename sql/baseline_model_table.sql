-- Creates baseline predictions for the training data
CREATE TABLE train_baseline AS
SELECT station_id,
       EXTRACT(isodow FROM hour_local)::int - 1 AS day_of_week,
       EXTRACT(HOUR from hour_local)::int AS hour,
       weather,
       COUNT(station_id) AS n_train_hours,
       PERCENTILE_DISC(0.9) WITHIN GROUP (ORDER BY shortfall_d) AS baseline_s
FROM train_trip_analysis
GROUP BY station_id, day_of_week, hour, weather
;

CREATE TABLE test_baseline AS
SELECT station_id,
       EXTRACT(isodow FROM hour_local)::int - 1 AS day_of_week,
       EXTRACT(hour   FROM hour_local)::int     AS hour,
       weather,
       COUNT(*) AS n_train_hours,
       PERCENTILE_DISC(0.9) WITHIN GROUP (ORDER BY shortfall_d) AS baseline_s
FROM trips_analysis
WHERE hour_local < '2026-01-01'
  AND weather IN ('Clear', 'Rain')
  AND station_id IN (SELECT DISTINCT station_id FROM train_trip_analysis)
GROUP BY station_id, day_of_week, hour, weather;

