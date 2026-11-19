# Power BI Dashboard Specification — Aviation Reliability & Performance

**Project:** Null Pointers — DL3004 Final Project  
**Scope:** Phase 3 dashboards (three pages), DAX measures and slicers  
**Source layer:** `project_reporting` views from `03_reporting_views.sql` and
`04_factor_analysis_views.sql`  
**Format note:** This Markdown is the build spec. The built Power BI Project lives at
`Phase3/PowerBI_Dashboard/PowerBI/Aviation.pbip`, with page screenshots in
`Phase3/PowerBI_Dashboard/Screenshots/`.

---

## 1. Model and KPI mapping

Connect Power BI to `aviation_dw` in **Import** mode. Load the Gold views listed in §5, plus
`project_dw.dim_date`, `dim_airport`, `dim_airline` and `dim_route`. Mark `dim_date` as the
date table. Use `dim_airport` twice (Active = origin, Inactive = destination) for the
role-playing join.

The handout's retail KPIs are mapped to aviation measures by team decision D2. Use the
right-hand names verbatim as field and measure names.

| Handout KPI | Aviation equivalent | Power BI name |
|---|---|---|
| Revenue | Passengers / seats from `fact_route_demand` | `Passengers`, `Seats` |
| Orders | Flights operated | `Flights` |
| Customers | Distinct routes / airports served | `Routes Served`, `Airports Served` |
| Channel | Airline or Season | `Airline`, `Season` |
| Product → Category → Region | Route → Airport → State | `Route`, `Airport`, `State` |

There is no fare data and no customer entity, so no monetary revenue measure is possible.
Load `project_dw.fact_flight` as a **hidden detail table** for the on-time and cancellation
measures; the visible visuals still read the Gold views.

### Handout view names

Keep these aliases visible in the model so a grader can find them:

| Handout view | Project view used |
|---|---|
| `vw_monthly_sales` | `vw_flight_monthly` |
| `vw_customer_analysis` | `vw_airport_delay` + `vw_route_reliability` (no airline×airport view is built) |
| `vw_product_performance` | `vw_route_demand_ranking` + `vw_route_reliability` |

---

## 2. DAX measures

```dax
Flights = SUM ( vw_flight_monthly[flights] )

Passengers = SUM ( vw_route_demand_ranking[passengers] )

Seats = SUM ( vw_route_demand_ranking[seats] )

Load Factor % = DIVIDE ( [Passengers], [Seats] )

Completed Flights =
CALCULATE (
    COUNTROWS ( fact_flight ),
    NOT fact_flight[is_cancelled],
    NOT fact_flight[is_diverted]
)

On-Time % =
DIVIDE (
    CALCULATE ( [Completed Flights], fact_flight[arr_delay_min] < 15 ),
    [Completed Flights]
)

Cancel % = DIVIDE ( SUM ( vw_flight_monthly[cancelled] ), [Flights] )

Avg Departure Delay =
AVERAGE ( vw_flight_monthly[avg_dep_delay_min] )

Routes Served = DISTINCTCOUNT ( vw_route_reliability[route_name] )

Airports Served = DISTINCTCOUNT ( vw_airport_delay[iata_code] )

Flights YTD = TOTALYTD ( [Flights], dim_date[full_date] )

Flights YoY % =
DIVIDE (
    [Flights] - CALCULATE ( [Flights], SAMEPERIODLASTYEAR ( dim_date[full_date] ) ),
    CALCULATE ( [Flights], SAMEPERIODLASTYEAR ( dim_date[full_date] ) )
)

Airline Rank =
RANKX ( ALL ( dim_airline[airline_name] ), [On-Time %] )
```

**YoY guard.** Add a `Report Window` slicer with `Jan–Aug` and `All months`. Set the default
to `Jan–Aug`; the `Flights YoY %` visual must stay blank for other selections. 2026 ends in
August, so full-year comparisons are invalid.

---

## 3. Page 1 — Executive Overview

**Purpose.** Establish the effect: reliability varies by time and place.

| Element | Visual | Source |
|---|---|---|
| KPI cards | Flights, Passengers, On-time %, Cancel %, Avg Departure Delay | `vw_flight_monthly`, hidden fact |
| Main trend | Line: monthly `Flights` and `On-Time %`, by `year` / `month` | `vw_flight_monthly` + hidden fact |
| Secondary | Column: monthly cancelled flights | `vw_flight_monthly` |
| Breakdown | Bar: `Avg Departure Delay` by `Season` | `vw_delay_cause_share` (via Season dimension) |
| Slicers | Year, Airline, Airport State, Report Window | `dim_date`, `dim_airline`, `dim_airport` |

**Caption.** “Flights are a deterministic 25% sample. Passengers are the full T-100 fact.”
Screenshot: `page1_executive.png`.

---

## 4. Page 2 — Detailed Analysis

**Purpose. Identify the causes and the affected routes.**

| Element | Visual | Source |
|---|---|---|
| Cause mix | 100% stacked column: five cause % by `Season` | `vw_delay_cause_share` |
| Weather | Scatter: `avg_dep_delay_min` vs `visibility_m`, coloured by `condition` | `vw_weather_delay` |
| Hour pattern | Line: delay by `hour_of_day`, with `scale_factor` on a second axis | `vw_hourly_congestion_scaled` + hidden fact |
| Route ranking | Top-10 bar: passengers with `Load Factor %` labels | `vw_route_demand_ranking` |
| Reliability | Bar: `Avg Departure Delay` by route | `vw_route_reliability` |
| Regional | Map or state bar: `departures` by state | `vw_airport_demand` + `dim_airport` |
| Tier matrix | Matrix: airline reliability tiers (High ≥80%, Medium 75–80%, Low <75%) | `Airline Rank`, hidden fact |
| Heatmap | Airport × Month average departure delay | `vw_airport_delay` + `dim_date` |

**Captions.** Weather is **2025 only** (Jan 1–Aug 27) and has no YoY. Hourly congestion is
scaled by 4; never quote `sampled_flights` as flights per day. Screenshot:
`page2_detailed.png`.

---

## 5. Page 3 — Decision Page

**Purpose.** Show the action, with the numbers behind it.

| Element | Visual | Source |
|---|---|---|
| Recommendation card | Text: “Protect ATL–MCO / MCO–ATL evening rotations” | `Passenger_Impact_Insights.md` §5 |
| Quadrant scatter | X = `Passengers`, Y = `On-Time %`, size = `Load Factor %`, by route-month | `vw_route_demand_ranking` + hidden fact |
| Supporting bar | Top-5 route-months by passengers, coloured by on-time % | same |
| Cause callout | Late aircraft is 37.4–41.3% of cause minutes by season | `vw_delay_cause_share` |
| Action list | Three numbered actions with target metrics | `Delay_Factor_Insights.md` §7, `Passenger_Impact_Insights.md` §5 |

**Caption.** “Top-right is high demand with low reliability — act there first.” Screenshot:
`page3_decision.png`.

---

## 6. View-to-page map

| View | Page(s) | Key fields |
|---|---|---|
| `vw_flight_monthly` | 1 | year, month, flights, cancelled, avg_dep_delay_min |
| `vw_route_reliability` | 2, 3 | route_name, flights, avg_dep_delay_min |
| `vw_airport_delay` | 2 | iata_code, state, avg_dep_delay_min |
| `vw_route_demand_ranking` | 2, 3 | route_name, passengers, seats, load_factor_pct |
| `vw_delay_cause_share` | 1, 2, 3 | season, five cause percentages |
| `vw_weather_delay` | 2 | condition, visibility_m, wind_speed_ms, avg_dep_delay_min |
| `vw_airport_demand` | 2 | iata_code, departures, passengers |
| `vw_hourly_congestion_scaled` | 2 | hour_of_day, sampled_flights, scale_factor, estimated_flights |

All these views already filter `-1` Unknown members internally, so no chart can surface
`UNK-UNK` or a junk airport as a real location.

---

## 7. Build order and acceptance

1. Load the model and create the eight relationships; verify `dim_date` is marked as a date table.
2. Add the DAX measures; check `Flights` matches the monthly view and `Passengers` matches Q8.
3. Build pages 1 → 2 → 3 in the order above.
4. Set the `Jan–Aug` default filter and test that YoY blanks outside that window.
5. Screenshots for all three pages are in `Phase3/PowerBI_Dashboard/Screenshots/`; combine them into the single Phase 3 screenshot PDF.

**Acceptance checks.** Page 1 cards show the 25% sample label; page 2 weather visual carries
the 2025-only caption; page 3 quadrant excludes `UNK-UNK`; all three screenshots exist.
