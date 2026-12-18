-- # of rides per day
CREATE TABLE hourly_rides AS
WITH rides AS(
    SELECT hour_local,
           SUM(pickups) AS n_rides
    FROM trips_analysis
    GROUP BY hour_local
)
SELECT w.hour_local,
       COALESCE(r.n_rides, 0) AS n_rides,
       EXTRACT(YEAR FROM w.hour_local)::int AS year,
       EXTRACT(MONTH FROM w.hour_local)::int AS month,
       TRIM(TO_CHAR(w.hour_local, 'Day')) AS day_of_the_week,
       EXTRACT(HOUR FROM w.hour_local)::int AS hour,
       EXTRACT(ISODOW FROM w.hour_local)::int IN (6, 7) AS is_weekend,
       w.weather, w.temp_c, w.precip_mm

FROM weather_hourly w
LEFT JOIN rides r
ON w.hour_local = r.hour_local;