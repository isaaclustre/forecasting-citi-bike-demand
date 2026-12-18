-- Find the years that contain duplicate values
SELECT EXTRACT(year FROM hour_local)::int AS year,
       COUNT(*) AS duplicated_keys
FROM (SELECT station_id, hour_local
      FROM trips_analysis
      GROUP BY station_id, hour_local
      HAVING COUNT(*) > 1) d
GROUP BY 1 ORDER BY 1;


-- Delete the duplicate rows in 2025
DELETE FROM trips_analysis a
USING trips_analysis b
WHERE a.station_id = b.station_id AND
      a.hour_local = b.hour_local AND
      a.ctid > b.ctid AND
      a.hour_local >= '2025-01-01' AND a.hour_local <'2026-01-01' AND
      a.pickups = 0 and a.returns = 0;


-- Check for Duplicates
SELECT EXTRACT(year FROM hour_local)::int AS year,
       COUNT(*) AS duplicated_keys
FROM (SELECT station_id, hour_local
      FROM trips_analysis
      GROUP BY station_id, hour_local
      HAVING COUNT(*) > 1) d
GROUP BY 1 ORDER BY 1;

-- Find the stations that are not for public use
SELECT start_station_id, start_station_name, COUNT(*) AS trips
FROM trips
WHERE start_station_name ILIKE ANY (ARRAY[
      '%charging%', '%depot%', '%test%', '%lab%', '%warehouse%', '%shop%', '%facility%'])
GROUP BY 1, 2
ORDER BY trips DESC;

-- The query above showed that non-public use stations have non-numerical id's. This query finds them all.
SELECT station_id, COUNT(*) AS station_hours, SUM(pickups) AS pickups
FROM trips_analysis
WHERE station_id !~ '^[0-9]+\.[0-9]+$'        -- IDs that are NOT "digits.digits"
GROUP BY station_id
ORDER BY pickups DESC;

-- Remove all stations whose id is not of an accepted form.
DELETE FROM trips_analysis
WHERE station_id !~ '^[0-9]+\.[0-9]+(_.*)?$' OR
      station_id = '1234.56';

--89,759,118 rows in trips_analysis
SELECT COUNT(station_id) FROM trips_analysis;

