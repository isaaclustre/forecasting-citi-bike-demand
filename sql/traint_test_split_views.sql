-- Training Set
CREATE TABLE train_trip_analysis AS
SELECT * FROM trips_analysis
WHERE hour_local < '2025-01-01' AND
      weather IN ('Clear', 'Rain');

-- Validation Set
CREATE TABLE validate_trip_analysis AS
SELECT * FROM trips_analysis
WHERE hour_local < '2026-01-01' AND
      hour_local >= '2025-01-01' AND
      weather in ('Clear', 'Rain');

-- Testing Set
CREATE TABLE test_trip_analysis AS
SELECT * FROM trips_analysis
WHERE hour_local < '2026-12-01' AND
      hour_local >= '2026-01-01' AND
      weather IN ('Clear', 'Rain');

CREATE INDEX ON test_trip_analysis (station_id, hour_local);
CREATE INDEX ON validate_trip_analysis (station_id, hour_local);
CREATE INDEX ON train_trip_analysis (station_id, hour_local);



