-- Weather Effect analysis
SELECT *
FROM hourly_rides
WHERE weather <> 'Unknown' AND
      hour_local < '2025-01-01';