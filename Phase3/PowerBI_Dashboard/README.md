# Power BI Dashboard - Aviation Reliability & Performance (Phase 3)

## Contents

| Path | What it is |
|---|---|
| `PowerBI/Aviation.pbip` | Open this in Power BI Desktop (Power BI Project format) |
| `PowerBI/Aviation.SemanticModel/` | Data model: tables, relationships, DAX measures (TMDL text files) and the loaded data cache |
| `PowerBI/Aviation.Report/` | The three report pages and their visuals (PBIR JSON) |
| `Screenshots/page1_executive.png` | Page 1 - Executive Overview |
| `Screenshots/page2_detailed.png` | Page 2 - Detailed Analysis |
| `Screenshots/page3_decision.png` | Page 3 - Decision Page |
| `tools/gen_pbip.py` | Script that generated the project from the `aviation_dw` database |

## How to open

1. Install Power BI Desktop (Microsoft Store) and keep the folder structure as it is.
2. Double-click `PowerBI/Aviation.pbip`. The data is already cached, so the pages show values immediately.
3. To reload from PostgreSQL, click **Refresh** and enter the database credentials
   (Database tab, server `localhost`, database `aviation_dw`). Accept the unencrypted-connection prompt.

## Data model

Import mode from PostgreSQL `aviation_dw`.

- Facts: `fact_flight` (25% deterministic sample, 2,932,587 rows), `fact_route_demand` (232,281 rows)
- Dimensions: `dim_date` (marked as date table, Unknown row excluded), `dim_time`, `dim_airline`,
  `dim_airport` (origin active, destination inactive - role-playing), `dim_route`, `dim_flight_status`, `dim_aircraft`
- Gold views loaded as-is: all 9 `project_reporting` views (`vw_flight_monthly`, `vw_delay_cause_share`, ...)
- 11 relationships, all single-direction from dimension to fact

## Key measures

| Measure | Definition |
|---|---|
| Total Flights | `COUNTROWS(fact_flight)` (25% sample) |
| Total Passengers / Total Seats | sums from `fact_route_demand` (full T-100) |
| Load Factor % | Passengers / Seats |
| On-Time % | completed flights with arrival delay < 15 min / completed flights |
| Cancel % | cancelled / total flights |
| Avg Departure Delay | average `dep_delay_min` |
| Late Aircraft % | late-aircraft minutes / all cause minutes |
| Flights YoY % (Jan-Aug) | 2026 vs 2025, months 1-8 only (2026 ends in August) |
| Airline Rank, Reliability Tier | RANKX on On-Time %; High >= 80%, Medium 75-80%, Low < 75% |
| Avg Arrival Delay (by Destination) | uses `USERELATIONSHIP` on the inactive destination relationship |

## Headline numbers (all data)

Flights 2,932,587 (sample) | Passengers 1,408,898,921 | On-time 77.2% | Cancelled 1.76% |
Avg departure delay 14.3 min | Flights YoY (Jan-Aug) +1.0% | Late-aircraft share 39.7% | Load factor 79.2%

## Differences from Dashboard_Specification.md

- Built on the fact and dimension tables (plus the Gold views) so that the Year / Airline / State / Season
  slicers filter every visual.
- Measures named `Total Flights`, `Total Passengers`, `Total Seats` (Power BI does not allow a measure to share
  a name with a column).
- The airport x month heatmap was left out to keep page 2 readable.
