# Delay Factor Insights — What Affects Aviation

**Project:** Null Pointers — DL3004 Final Project  
**Scope:** Phase 3 factor analysis — causes, weather, schedule, congestion, aircraft  
**Evidence:** `Phase3/01_analytical_queries.sql` (Q4–Q7, Q10a) and
`Phase3/04_factor_analysis_views.sql`  
**Format note:** Markdown is the source of truth; generated PDF: `Phase3/Reports/Delay_Factor_Insights.pdf`.

---

## 1. Headline

The largest measured contributor to delay minutes is **late aircraft** (37.4–41.3% of
cause minutes across seasons), followed by **carrier** (31.2–35.5%) and **NAS / air-traffic**
(19.5–24.3%). Weather is a small share of total delay minutes **on average**, but it is a
strong conditional effect: flights in precipitation-average hours carried **27.87** minutes
of departure delay versus **13.70** in clear conditions. Time of day and day of week are
also material: evening departures and Sundays are the worst slots in the sample.

All flight figures come from the deterministic **25% sample** (`raw_id % 4 = 0`). Rates,
shares and averages survive sampling; raw counts do not.

---

## 2. Delay-cause share by season

Shares are of the **five cause-minute columns combined**, not of flight counts. Cancelled
and diverted flights are excluded because their cause columns are `NULL` by rule. Source:
Q4 in `01_analytical_queries.sql`; the same logic is published as
`project_reporting.vw_delay_cause_share`.

| Season | Carrier % | Weather % | NAS % | Security % | Late aircraft % |
|---|---:|---:|---:|---:|---:|
| Fall | 32.61 | 4.56 | 24.32 | 0.12 | 38.39 |
| Spring | 32.18 | 5.94 | 22.06 | 0.14 | 39.68 |
| Summer | 31.21 | 6.66 | 20.66 | 0.14 | **41.33** |
| Winter | **35.49** | **7.46** | 19.46 | 0.14 | 37.44 |

Each row sums to 100%. Two patterns matter:

- **Late aircraft peaks in summer (41.33%)** — a knock-on effect, so a disruption early in
  the day propagates through subsequent legs.
- **Carrier and weather peak in winter** (35.49% and 7.46%). NAS is relatively largest in
  fall (24.32%). Security is effectively constant at ~0.1%.

---

## 3. Weather versus delay — 2025 only

Source: Q7 in `01_analytical_queries.sql`, joining flight to hourly local-time weather on
airport + date + scheduled hour. NOAA observations end **2025-08-27**, so this is a 2025
comparison only; there is no 2026 weather and no weather YoY.

| Condition | Sampled flights | Avg dep delay (min) | Avg visibility (m) | Avg wind (m/s) |
|---|---:|---:|---:|---:|
| Precipitation | 77,730 | **27.87** | 13,322 | 8.3 |
| Clear | 647,212 | 13.70 | 19,814 | 9.0 |

**Reading.** Precipitation hours roughly double average departure delay, and visibility is
about 6,500 m lower. Average wind is slightly *lower* in the precipitation group, so wind
alone is not the driver in this grouping. `vw_weather_delay` publishes the same join at
flight-day-hour grain (123,355 rows, 0 bad keys) for a scatter or box plot.

---

## 4. Schedule factors

### 4.1 Departure hour

Source: Q5a. Completed flights only, minimum 1,000 sampled flights per hour.

| Worst hours | Avg dep delay | Best hours | Avg dep delay |
|---|---:|---|---:|
| 20:00 | 24.26 | 06:00 | 4.13 |
| 19:00 | 24.07 | 07:00 | 4.77 |
| 18:00 | 23.44 | 08:00 | 5.86 |
| 21:00 | 22.61 | 05:00 | 4.43 |
| 17:00 | 21.95 | 11:00 | 10.92 |

Delay climbs steadily from early morning into the evening bank. Note that the `is_peak`
flag does **not** identify the worst hours: 17:00–19:00 are flagged peak and are bad, but
20:00–21:00 are worse and flagged off-peak. Use `hour_of_day` for the chart, not `is_peak`.

### 4.2 Day of week

Source: Q5b. Completed flights only, minimum 1,000 sampled flights.

| Day | Avg dep delay | Day | Avg dep delay |
|---|---:|---|---:|
| Sunday | **17.89** | Saturday | 13.32 |
| Monday | 16.39 | Tuesday | 10.78 |
| Friday | 15.16 | Wednesday | 10.71 |
| Thursday | 14.43 | | |

Sunday and Monday are the worst two days, consistent with the late-aircraft share: the
weekend bank feeds delays into the next operating days.

---

## 5. Congestion

Raw `COUNT(*)` from the sampled flight fact is **never** presented as flights per day.
Two correct sources are used instead:

- **Airport-level demand:** `project_reporting.vw_airport_demand`, built on the **full**
  T-100 fact using `departures_performed`. This is the preferred measure for congestion.
- **Hourly congestion:** `project_reporting.vw_hourly_congestion_scaled`, which carries
  `scale_factor = 4` alongside `sampled_flights` so the estimate cannot be quoted as a
  full count.

The schedule pattern in §4 is the observed delay side of the congestion story; the full
T-100 departure measure supplies the exposure side. The two are compared through the
conformed Date, Airport and Route dimensions.

---

## 6. Aircraft age and model

Source: Q10a in `01_analytical_queries.sql`, joined to the FAA-derived `dim_aircraft`
snapshot. Completed flights only, minimum 500 sampled flights per group.

| Age band | Manufacturer | Sampled flights | Avg dep delay (min) |
|---|---|---:|---:|
| 20+ | BOMBARDIER INC | 152,027 | **21.47** |
| 10–19 | BOMBARDIER INC | 85,198 | 20.47 |
| 10–19 | AIRBUS | 161,334 | 19.03 |
| 20+ | AIRBUS INDUSTRIE | 170,370 | 18.06 |
| 10–19 | BOEING | 420,392 | 13.63 |
| 0–4 | BOEING | 275,988 | 13.06 |

**Reading.** Older Bombardier and Airbus Canada groups sit at the top of the delay ranking;
newer Boeing groups sit at the bottom. This is an **association, not a causal claim**: age
band is confounded with airline, route mix and aircraft role. `dim_aircraft` is a single FAA
snapshot with Type 1 upserts, so there is no SCD history to model change over time.
Q10b ranks routes by distinct aircraft as a supporting fleet-utilisation measure.

---

## 7. Limitations

- Flight counts are from the 25% sample; cause shares, averages and hour/day patterns are
  estimates, not full-population totals.
- Cause minutes are only reported for non-cancelled, non-diverted flights; the denominator
  deliberately excludes those outcomes.
- Weather is 2025-only (Jan–Aug 27) and uses airport **local** hour after UTC conversion in
  ETL. No weather YoY chart is possible.
- Aircraft age is from one registry snapshot and is confounded by airline and route mix.
- `is_peak` is a supplied attribute, not a reliable predictor of the worst delay hours.
