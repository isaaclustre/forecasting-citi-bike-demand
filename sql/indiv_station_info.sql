CREATE TABLE stations AS
WITH ev AS (
    SELECT start_station_id AS station_id,
           start_station_name AS name,
           start_lat AS lat,
           start_lng AS lng
    FROM trips
    WHERE started_at >= '2025-01-01'
    UNION ALL
    SELECT end_station_id, end_station_name, end_lat, trips.end_lng
    FROM trips
    WHERE ended_at >= '2025-01-01'
)
SELECT station_id,
       MODE() WITHIN GROUP (ORDER BY name) AS station_name,
       PERCENTILE_CONT(0.5) WITHIN GROUP ( ORDER BY lat ) AS lat,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY lng) AS lng,
       COUNT(*) AS n_events
FROM ev
WHERE station_id IN (SELECT DISTINCT station_id FROM train_trip_analysis) AND
      lat IS NOT NULL AND lng IS NOT NULL
GROUP BY station_id;


