-- # hours, avg pickups, and avg shortfall for each is_weekend x hour_of_day x weather scenario
CREATE TABLE per_condition_stats AS
WITH weather AS (
    SELECT EXTRACT(ISODOW FROM hour_local)::int IN (6, 7) AS is_weekend,
           EXTRACT(HOUR from hour_local)::int AS hour,
           weather, pickups, shortfall_d
    FROM trips_analysis
    WHERE hour_local < '2025-01-01'
    AND weather IN ('Clear', 'Rain')
)
SELECT is_weekend, hour, weather,
       COUNT(*) AS station_hours,
       AVG(pickups) AS avg_pickups,
       AVG(shortfall_d) AS avg_shortfall
FROM weather
GROUP BY is_weekend, hour, weather
ORDER BY avg_pickups;

-- For each station, the # of hours, avg pickups, priority tier, average shortfall, proportion of hours
-- when 0 pickups were made, proportion of hours when shortfall = 0 (every rider who wanted a bike could get one).
CREATE TABLE per_station_stats AS
WITH per_station AS (
SELECT station_id,
       COUNT(*) AS n_hours,
       COUNT(*) FILTER (WHERE pickups = 0)::numeric / COUNT(*) AS zero_pickup_proportion,
       COUNT(*) FILTER (WHERE shortfall_d = 0)::numeric / COUNT(*) AS zero_shortfall_proportion,
       AVG(pickups) AS avg_pickups,
       AVG(shortfall_d) AS avg_shortfall,
       VAR_SAMP(shortfall_d) AS var_shortfall
FROM trips_analysis
WHERE weather IN ('Clear', 'Rain') AND
      hour_local < '2025-01-01'
GROUP BY station_id)
SELECT *,
       var_shortfall / NULLIF(avg_shortfall, 0) AS dispersion_index,
       CASE NTILE(3) OVER (ORDER BY avg_pickups) WHEN 1 THEN 'low' WHEN 2 THEN 'med' ELSE 'high' END AS priority_tier
FROM per_station;



