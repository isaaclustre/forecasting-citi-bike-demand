# How Many Bikes Should Each Station Start the Hour With?

Tableau Dashboard: https://public.tableau.com/app/profile/isaac.lustre/viz/CitiBikeStationDemandPlanner/Dashboard#1

Interactive Map: https://isaaclustre.github.io/forecasting-citi-bike-demand/

<p align="center">
  <a href="https://public.tableau.com/app/profile/isaac.lustre/viz/CitiBikeStationDemandPlanner/Dashboard#1">
    <img src="assets/preview.png" alt="Dashboard preview" width="800">
  </a>
</p>

A demand-forecasting analysis of New York's bike-share system that (1) measures how much rain and snow change ridership, (2) defines a station-hour
shortfall target that captures how close a station comes to running empty, (3) compares a historical baseline, a negative binomial model, and a
LightGBM quantile model at recommending starting stock, and (4) turns the chosen model into a station-by-hour stocking plan.

## Summary

1. Rain cuts hourly rides by 53.2% (95% CI: 51.3%–55.1%) and a snow day cuts them by 31.0% (95% CI: 24.3%–37.2%), after controlling for
temperature, month, year, and the hour-of-day pattern on weekdays and weekends.
2. Shortfall is heavily overdispersed (variance greater than mean). The median station has a variance-to-mean ratio of 1.75, and 99.5% of stations exceed 1, which rules out a
Poisson model and motivates a negative binomial one instead.
3. On held-out 2026 data, the negative binomial model (Model A) covers 92.2% of station-hours against a 90% target, with 3.1% lower pinball loss
than the historical baseline. Its advantage is concentrated in rain, where pinball loss falls by 14.6%.
4. The LightGBM quantile model (Model B) did not beat the baseline on test data (pinball 0.305 vs 0.290), so the negative binomial model is the
recommended one for deployment.

## Business problem

A bike-share operator rebalances its fleet with trucks, moving bikes from stations that fill up to stations that run dry. Every truck run is planned
around how many bikes should be sitting at a station when the hour starts. If there are too few bikes, a potential rider is lost due to lack of availability. 
Too many, and the bikes sit idle when they could have been used at another busier station. 

A forecast of *average* demand does not answer this. A station that averages 3 bikes of net outflow per hour will still run empty in roughly half
of its hours if it is stocked with exactly 3. The operator needs an **upper quantile** of demand: a stock level that is enough most of the time,
without being so cautious that it ties up the fleet. This project uses the 90th percentile: how many bikes are needed at this station so that it runs out only 90% of the time?

This project answers the following two questions:
1. How much does weather move demand, and is the effect large enough to plan around?
2. Can a station-level model recommend starting stock better than simply repeating each station's history?

### Analytical Questions and Key Performance Indicators

**Claim 1: Does weather change ridership?**

$$H_0:\ \beta_{\text{rain}} = 0$$
$$H_1:\ \beta_{\text{rain}} \neq 0$$

where β_rain is the coefficient on the rain indicator in a negative binomial regression of hourly rides. Snow is tested the same way. Rejecting the
null establishes that weather belongs in the model. The effect of the coefficient indicates how much it changes demand. 

**Claim 2: Does a model beat the station's own history?**

Each model recommends a stock level s for every station-hour, and is scored against the realized shortfall D on years it never saw. The model is
preferred only if it lowers pinball loss on the test year while keeping coverage close to 90%.

The target, **shortfall D**, is defined for each station and hour. Let P(t) and R(t) be the cumulative pickups and returns from the start of the hour
up to minute t. Then

$$D = \max\Big(0,\ \max_{t \in \text{hour}} \big[P(t) - R(t)\big]\Big)$$

D is the largest difference in pickups and returns throughout an hour, so a station that starts with D bikes would likely not run empty. 

| KPI | Definition | Why it is measured |
|---|---|---|
| **Shortfall (D)** | Largest running excess of pickups over returns within the hour | The quantity a starting stock must cover |
| **Recommended stock (s\*)** | A model's predicted 90th percentile of D | The number the company should pursue |
| **Coverage** | Share of station-hours where s\* ≥ D | Calibration check. Should sit near 90% |
| **Average bikes** | Mean of s\* across station-hours | The cost side. Coverage can always be bought with more bikes |
| **Pinball loss (α = 0.9)** | 0.9·(D − s\*) when short, 0.1·(s\* − D) when over | The primary score. Penalizes under-stocking 9x more than over-stocking, implied by the 90% target |
| **Average shortfall when short** | Mean of D − s\* over the hours that ran short | How bad the misses are, not just how often they happen |
| **Dispersion index** | Var(D) / Mean(D) per station | Whether a Poisson model is adequate (index ≈ 1) or a negative binomial is needed (index > 1) |

**Decision rule.** Models are compared on the 2025 validation year, and the winner is chosen there. That model is refit on 2022–2025 and scored
once on January–November 2026. The test year is never used to choose between models.

## Data

[**Citi Bike System Data**](https://citibikenyc.com/system-data), the public trip histories published by the operator of NYC's bike-share system.
Files from January 2022 onward are used, since earlier files follow a different schema.

[**NOAA Global Historical Climatology Network**](https://www.ncei.noaa.gov/products/global-historical-climatology-network-hourly), hourly (GHCNh) and
daily (GHCN-Daily) observations from a single NYC weather station.

One row of the analysis table is one station-hour.

| Metric | Value |
|---|---|
| Trips loaded | 198,981,079 |
| Period | Jan 2022 – Nov 2026 |
| Public NYC stations | 2,404 |
| Station-hours: train (2022–2024) | 49.0M |
| Station-hours: validation (2025) | 18.1M |
| Station-hours: test (Jan–Nov 2026) | 16.6M |
| Test hours scorable by all three models | 91.9% |

| Field | Type | Meaning |
|---|---|---|
| `station_id` | text | Citi Bike station identifier |
| `hour_local` | timestamp | Start of the hour, New York time |
| `pickups` | int | Trips starting at the station in the hour |
| `returns` | int | Trips ending at the station in the hour |
| `shortfall_d` | int | The target D defined above |
| `weather` | text | Clear, Rain, Snow, or Unknown |
| `temp_c` | float | Air temperature |
| `precip_mm` | float | Hourly precipitation |

**Weather labels.** An hour is labelled Rain when precipitation is at least 0.3 mm. Snow is measured by the day, so a day with snow will count for 24 hours. 
A snow day is counted when there's at least 3mm of daily snowfall or when snow depth is at least 25 mm. GHCNh timestamps are in UTC and are converted to New York time before
joining. Routine (FM-15) reports are used. After September 2025, a blank precipitation value means zero.

**Station-hours with no trips are included.** For each station, every hour between its first and last appearance is generated, and hours with no
trips get zeros. Without this step, the data would only contain busy hours and every model would greatly overestimate demand.

### Assumptions made in place of missing data

| Missing | Why it's missing | Assumption |
|---|---|---|
| **Dock capacity** | Trip files do not include station size | Recommendations are not capped at a station's dock count |
| **Rebalancing moves** | Truck and valet moves are not recorded as trips | Observed returns are treated as rider returns |
| **Weather per station** | One weather station covers the city | Rain and snow are assumed citywide in each hour |

Three further limits are not assumptions but hard ceilings on what can be claimed:

- **Censored demand.** Cases where customer who wanted a bike but found an empty station are unrecorded. So, demand is understated at the stations that run out most often. 
- **Station scope.** Depots, test stations, and Jersey City and Hoboken stations are excluded. Only IDs matching the public NYC format
(`^[0-9]+\.[0-9]+(_.*)?$`) are kept.
- **No inventory data.** Starting bike counts are not observed, so the analysis can say what stock *would have* been needed, not whether
stations actually had it.

## Method

The analysis is done in eleven steps grouped into four chapters. Steps 1–3 build the data. Steps 4–5 describe how demand behaves. Steps 6–9 build
and choose a model. Steps 10–11 turn the result into the map and dashboard.

| Step | What it establishes |
|---|---|
| Step 1: Load and filter trips | Nearly 199M trips loaded month by month into PostgreSQL. Non-public and New Jersey stations removed, and duplicate keys from a concurrent load cleaned and blocked with a primary key |
| Step 2: Shortfall target D | Computed entirely in SQL. Pickups enter as +1 and returns as −1, ordered by time, and a running sum per station-hour finds the deepest point the count reaches. Ties are ordered pickups first, so a simultaneous pickup and return counts against the station |
| Step 3: Weather labels and zero-filling | Each station-hour labelled Clear, Rain, Snow, or Unknown, and hours with no trips filled with zeros so the target reflects quiet hours as well as busy ones |
| Step 4: Weather effect regression | Negative binomial regression of hourly rides on rain, snow, temperature, month, year, and hour × weekend, with standard errors clustered by day. Clustered because hours within a day share weather and are not independent |
| Step 5: Descriptive profile | Hourly shortfall curves for weekdays and weekends, the rain ratio, per-station dispersion, and a three-tier split of stations by average shortfall |
| Step 6: Train / validation / test split | By calendar year, not at random. A random split would leak tomorrow's weather and next week's demand into training, so the score would overstate real-world accuracy |
| Step 7: Baseline | The historical 90th percentile of D for each station, day of week, and hour. The rule an operator could apply with no model at all |
| Step 8: Model A, negative binomial | For each station, the mean is a product of three factors: day × hour, month, and rain. Fit by iterative proportional fitting on aggregated counts, which gives the same estimate as a Poisson GLM in a fraction of the time. A per-station dispersion α is set by method of moments, and the 90th percentile is read from the negative binomial distribution |
| Step 9: Model B, LightGBM quantile | Gradient-boosted trees with a quantile objective at α = 0.9, station as a categorical feature, and early stopping on the validation year. Predictions are rounded to whole bikes, with ordinary rounding chosen on validation |
| Step 10: Validation, selection, and test | All three models scored on 2025. The winner is refit on 2022–2025 and scored once on 2026 |
| Step 11: Export | Per-month recommendation grids for every station × day × hour × weather, written to JSON for the map and CSV for Tableau |

### Why the negative binomial is fit by iterative proportional fitting

Fitting 2,404 separate negative binomial regressions with a standard optimizer took hours, crashed the kernel when the full 49M rows were loaded,
and failed to converge for sparse stations. The model's mean has a specific shape, the product of three categorical factors, and for that shape
the Poisson maximum-likelihood equations reduce to a simple condition: for every factor level, total predicted D must equal total observed D.

Iterative proportional fitting solves this condition directly. It cycles through the three factors, and rescales each so that predicted and
observed totals match. It only needs aggregated counts (hours, sum of D, sum of D²), not individual rows. On synthetic data it matched
`statsmodels`' Poisson GLM to within 1e-14, and it fits all stations in seconds.

The Poisson fit gives the mean. Overdispersion is then handled separately: each station's α is estimated by method of moments,

$$\hat{\alpha} = \frac{\sum (y - \mu)^2 - y}{\sum \mu^2}$$

and the recommendation is the 90th percentile of a negative binomial with that mean and dispersion. The mean estimate stays consistent even when the
data are not Poisson, which is what makes separating the two steps valid.

| Quantity | Point Estimate | 95% CI | Base |
|---|---|---|---|
| Rain effect on hourly rides | −53.2% | (−55.1, −51.3) | 2022–2024 hours |
| Snow-day effect on hourly rides | −31.0% | (−37.2, −24.3) | 2022–2024 hours |
| Rain effect on shortfall, median station | −45.6% | IQR (−50.2, −41.3) | Model A, per station |
| Median dispersion index | 1.75 | – | per station |

### Model comparison

Validation (2025), used to choose the model:

| Model | Coverage | Avg bikes | Pinball loss | Rain pinball |
|---|---|---|---|---|
| Baseline | 91.9% | 2.18 | 0.280 | 0.232 |
| **Model A: negative binomial** | **92.1%** | **2.14** | **0.271** | **0.193** |
| Model B: LightGBM (rounded) | 92.7% | 2.21 | 0.276 | – |

Test (January–November 2026), scored once after refitting on 2022–2025:

| Model | Coverage | Avg bikes | Pinball loss | Rain coverage | Rain pinball |
|---|---|---|---|---|---|
| Baseline | 91.5% | 2.255 | 0.290 | 91.4% | 0.226 |
| **Model A: negative binomial** | **92.2%** | **2.293** | **0.281** | **93.8%** | **0.193** |
| Model B: LightGBM | 91.7% | 2.252 | 0.305 | 93.9% | 0.204 |

Coverage by demand tier on test (Baseline / Model A / Model B):

| Tier | Baseline | Model A | Model B |
|---|---|---|---|
| High | 89.3% | 89.9% | 88.7% |
| Medium | 91.5% | 92.2% | 91.6% |
| Low | 93.9% | 94.4% | 94.7% |

## Recommendation

**Use the negative binomial model to set starting stock, and adjust it for rain before trucks go out.**

Model A, the negative binomial regression, is the only model that beat the baseline on both the validation and the test year. Over all hours its pinball loss is 3.1% lower than the
baseline's, for 1.7% more bikes on average. The overall gain is modest because in clear weather a station's history is already a good guide to its
future. The gain is concentrated in rain: pinball loss falls by 14.6%, and coverage rises from 91.4% to 93.8%. The baseline has no way to know it is
raining, so in rain it keeps stocking for a dry day.

Gradient boosting was not worth its complexity here. It was competitive on validation but lost to the baseline on test. With station as the main
feature and demand driven mostly by day, hour, and weather, a three-factor model with the right distribution captures nearly everything the trees
could find, and is easier to explain to the people dispatching the trucks.

### Where the stock should go

**Rain halves demand, so cut stock rather than hold it.** The median station's shortfall falls 45.6% in rain. Bikes pulled from wet-weather
stations can cover the stations that stay busy, which is where the model's rain advantage comes from.

**The peaks are predictable.** Weekday shortfall peaks at 5 PM (1.98 bikes per station) and 8 AM (1.81), and weekend shortfall is a broad hump
around 2 PM (1.43). Truck runs should finish before these windows, not during them.

**Busy stations need a higher quantile.** Every model falls just short of 90% coverage at high-demand stations (Model A: 89.9%), and exceeds it at
low-demand stations (94.4%). A single 90% target over-stocks quiet stations and under-stocks busy ones. A natural next step is to set the quantile
by tier, for example 92% for high-demand and 88% for low-demand stations, and re-check coverage.

**Some stations need a buffer, not a better forecast.** At the most volatile stations, the 90th percentile sits far above the mean. E 17 St &
Broadway averages a shortfall of 6.9 bikes but needs 13.9 to cover 90% of hours. These stations, clustered around Penn Station and Union Square,
are better served by standing reserves than by tighter predictions.

## Limitations

**Demand is censored at empty stations.** When a station is empty, the riders who wanted a bike leave no trip. D therefore understates true demand
exactly where it matters most, at the busiest stations, and the recommendations inherit that bias downward. This likely contributes to the
high-tier under-coverage.

**Stations are treated independently.** A rider who finds one station empty usually walks to the next one. That spillover moves demand between
neighbouring stations, and the model does not account for it.

**Rebalancing is invisible.** Trucks and valets restock stations during the hour, and none of it appears in trip data. Some of the shortfall the
model plans for was already being covered by the operator.

**Dock capacity is not capped.** A recommendation above a station's number of docks cannot be met. Capacity data would be needed to clip the plan.

**One weather station for the whole city.** A shower over Brooklyn and dry skies in Manhattan get the same label, which blurs the rain effect toward
zero.

**The test year is partial.** January–November 2026 omits December, so the holiday-season pattern is scored on validation only.

## Repository structure

```
citi-bike-demand/
├── README.md
├── requirements.txt
├── .gitignore
├── sql/                                    # builds the database
│   ├── create_trips_analysis_table.sql     # trips, load_log, weather_hourly, trips_analysis,
│   │                                       #   load_trip_analysis() and fill_zero_hours()
│   ├── create_hourly_rides_table.sql       # hourly_rides, input to the Step 4 regression
│   ├── per_condition_station_tables.sql    # Step 5: per_condition_stats, per_station_stats
│   ├── traint_test_split_views.sql         # train / validation / test tables
│   ├── aggregate_tables.sql                # *_agg tables the models train on
│   ├── baseline_model_table.sql            # train_baseline, test_baseline
│   └── indiv_station_info.sql              # stations: names and coordinates
├── queries/                                # checks and one-off queries
│   ├── clean_trips_analysis_queries.sql    # removes duplicates and non-public stations
│   ├── weather_effect_query.sql
│   └── row_count_query.sql
├── python/
│   ├── load_data.ipynb                     # loads the monthly trip files into PostgreSQL
│   └── analysis.ipynb                      # Steps 4–11
├── data/
│   ├── raw/                                # gitignored: trip CSVs and NOAA files
│   └── processed/
│       ├── modelA/                         # Model A factors and validation results
│       ├── modelA_final/                   # Model A refit on 2022–2025
│       ├── results/                        # test results
│       ├── tableau/                        # CSVs sourced by the dashboard
│       ├── per_condition_stats.csv
│       ├── per_station_stats.csv
│       └── weather_effects.csv
├── docs/                                   # GitHub Pages site
│   ├── index.html                          # interactive station map
│   └── data/                               # month_01.json … month_12.json, stations.json
└── assets/
    └── preview.png
```

## Reproducing

Requires Python 3.10 or newer and PostgreSQL 16 or newer (developed on PostgreSQL 18).

**1. Environment**

```bash
git clone https://github.com/isaaclustre/citi-bike-demand.git
cd citi-bike-demand
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
```

**2. Fetch the raw data**

Download the Citi Bike trip files from the [system data page](https://s3.amazonaws.com/tripdata/index.html): the yearly archives for 2022 and 2023,
and the monthly files from January 2024 onward. Download the GHCNh hourly file and the GHCN-Daily file for the weather station into `data/raw/`.

The full trip history is roughly 40 GB uncompressed. Loading one year at a time and deleting each file after it loads keeps disk use manageable.

**3. Create the database and load trips**

```bash
createdb citibike
psql citibike -f sql/01_load_trips.sql
```

Verify: `SELECT COUNT(*) FROM trips;` should return **198,981,079** for January 2022 through November 2026.

**4. Build the analysis tables**

```bash
psql citibike -f sql/02_trips_analysis.sql
psql citibike -f sql/03_fill_zero_hours.sql
psql citibike -f sql/04_weather.sql
psql citibike -f sql/05_step5_descriptives.sql
psql citibike -f sql/06_splits_and_aggregates.sql
```

`load_trip_analysis()` and `fill_zero_hours()` take a start and end date, so each year can be built separately. Run one year at a time, and never two
at once: concurrent runs write duplicate station-hours. The primary key on `(station_id, hour_local)` will reject them.

**5. Run the analysis**

Open `python/analysis.ipynb` and run all cells. It prompts for the Postgres password via `getpass` and connects to `localhost:5432/citibike`. The
notebook fits the weather regression, the baseline, Model A and Model B, scores them, and writes the model factors, results, map JSON, and Tableau
CSVs to `data/processed/` and `docs/data/`.

**6. View the outputs**

- **Map:** `cd docs && python -m http.server`, then open `http://localhost:8000`. The page loads its JSON with `fetch`, so it must be served rather
than opened as a file.
- **Dashboard:** open the Tableau Public link above, or connect Tableau to the CSVs in `data/processed/tableau/`.

## Tech stack

| Software | Utilization |
|---|---|
| **PostgreSQL 18** | Loading ~199M trips, computing the shortfall target with window functions, zero-filling station-hours, weather joins, and the aggregated tables the models train on |
| **DataGrip** | Writing and running the SQL |
| **Python** | pandas and NumPy for data handling, statsmodels for the weather regression, SciPy for negative binomial quantiles, LightGBM for the quantile model, psycopg2 for the database connection |
| **Jupyter** | The analysis notebook, run end to end |
| **HTML, CSS, JavaScript + Leaflet** | The interactive station map, served with GitHub Pages |
| **Tableau Public** | The dashboard, with parameters for month, day type, hour, weather, and demand tier |

## Author

**Isaac Lustre**, Applied Mathematics, University of Southern California.
https://www.linkedin.com/in/isaac-lustre-548a71318/
https://github.com/isaaclustre/forecasting-citi-bike-demand