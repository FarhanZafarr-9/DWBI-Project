# Business Insights Report — Aviation Reliability & Performance

**Project:** Null Pointers — DL3004 Final Project  
**Scope:** Phase 3 OLAP analytics, performance optimisation and BI dashboard  
**Format note:** this Markdown file is the source-of-truth outline for the PDF report. The
PDF is generated from it later; no PDF is committed.

**Evidence:** `Indexing_Performance_Report.md`, `Delay_Factor_Insights.md`,
`Passenger_Impact_Insights.md`, `Dashboard_Specification.md`,
`Final_Presentation_Outline.md`.

---

## Page 1 — Architecture at a glance

### Medallion layer mapping

No physical table was renamed. The handout's medallion labels map to this project as
follows:

| Layer | Project object |
|---|---|
| Bronze (raw) | `project_staging.stg_*_raw` |
| Quality gate / quarantine | `stg_rejected_rows`, `dq_check_result` |
| Silver (clean) | `project_staging.stg_*_clean` |
| Dimensional DW | `project_dw` — 8 dimensions, 4 facts |
| Gold (marts) | `project_reporting` — views and materialized views |
| Audit | `etl_batch`, `etl_run_log` |

The same mapping appears in `README.md`. Bronze lands the eight flat source CSVs;
the quality gate quarantines malformed rows; Silver applies types and standardisation;
the dimensional DW holds conformed dimensions and four facts; Gold exposes reporting
views to Power BI. `etl_batch` and `etl_run_log` record every run alongside the layers.

### KPI mapping decision (D2)

The Phase 3 handout uses Retail-style KPIs. The team agreed this mapping; no separate
instructor sign-off is needed. Use the names in the right-hand column **verbatim** as
Power BI field and measure names so the dashboard and this report match.

| Handout KPI | Project equivalent | Power BI name |
|---|---|---|
| Revenue | Passengers / seats from `fact_route_demand` | `Passengers`, `Seats` |
| Orders | Flights operated — `COUNT(*)` from `fact_flight` | `Flights` |
| Customers | Distinct routes or airports served | `Routes Served`, `Airports Served` |
| Channel | Airline or Season | `Airline`, `Season` |
| Product → Category → Region | Route → Airport → State | `Route`, `Airport`, `State` |

There is no fare data and no customer entity in the sources, so "Revenue" and
"Customers" are explicitly represented by the closest available measures. Every
chart that uses a sampled count is labelled as such; see the limitations section.

---

## Thesis and narrative order

**The report answers one question: what affects flight delays, and how does that
affect passengers?** Year-over-year change is a supporting slice, not the headline.
The Phase 1 proposal said "no multi-year trends"; the like-for-like Jan–Aug comparison
is a documented extension made possible by the extra 2026 data, and it never replaces
the factor analysis.

The sections follow the evidence chain:

1. **Establish the effect.** Reliability varies by month, hour and airport — the
   trend and cancellation views establish that delays are not uniform.
2. **Identify the causes.** Delay-cause share by season (carrier, weather, NAS,
   security, late aircraft), then the weather join, hour/weekday congestion and
   aircraft-age/model factors. This is the "what affects aviation" half.
3. **Show the consequence.** Load factors and high-demand / low-reliability routes
   connect delays to passengers. This is the "how it affects" half and the strongest
   business payoff.
4. **Close with the opportunity.** Busy routes with poor on-time performance are
   where reliability improvements matter most.

Every chart caption states the population it uses: either the 25% deterministic
sample (`raw_id % 4 = 0`), the full T-100 demand fact, or a like-for-like M1–M8
window. Raw counts from the sampled flight fact are never presented as full volumes.

---

## Scope reconciliation: Phase 1 intent → Phase 2 delivery

The submitted Phase 1 PDFs are **not** rewritten. This table and `PROJECT_CONTEXT.md`
are the single reconciliation point for an evaluator:

| Phase 1 intent | Phase 2 delivery |
|---|---|
| One calendar year (2025) | 2025 + 2026 Jan–Aug (like-for-like YoY on M1–M8 only) |
| Weather for 15 airports | 30 NOAA stations |
| Schema `dw` | `project_staging` / `project_dw` / `project_reporting` |
| "No multi-year trends" | YoY added as a documented, supporting extension |

Two further scope facts carry into Phase 3:

- **No fare data.** DB1B was dropped, so revenue is represented by passengers and
  seats from `fact_route_demand`. There is no customer entity.
- **No 2026 weather.** NOAA ends 2025-08-27, so a weather YoY chart is impossible
  with these sources. Weather factors are analysed on 2025 only.

---

## Report outline

Remaining sections are built from the Phase 3 views and queries. Each insight cites
the view or query it came from.

1. KPI mapping decision (the handout's Revenue / Orders / Customers / Channel labels)
2. Thesis and scope reconciliation *(above)*
3. Delay-cause analysis by season
4. Weather, congestion and aircraft-age factors
5. Demand versus reliability
6. Like-for-like YoY (supporting slice only)
7. Dashboard walkthrough
8. Limitations and caveats *(below)*

---

## Limitations and caveats

- **Sampled flight fact.** `fact_flight` and `fact_aircraft_route` are a deterministic
  25% sample (`raw_id % 4 = 0`). Rates, averages and shares survive sampling; raw
  counts and sums do not. Every chart based on them is labelled as sampled.
- **Congestion counts.** Raw `COUNT(*)` from the sampled flight fact is **never**
  shown as flights-per-day. Hourly congestion uses
  `project_reporting.vw_hourly_congestion_scaled`, which carries an explicit
  `scale_factor = 4`; airport-level demand uses the full T-100
  `departures_performed` measure via `vw_airport_demand`.
- **Weather coverage.** NOAA ends 2025-08-27 and has no 2026 data. The weather-delay
  view is restricted to 2025-01-01..2025-08-27; **weather YoY is impossible** with
  these sources, so no such chart is produced.
- **Delay-cause denominator.** Cause shares exclude cancelled and diverted flights,
  whose delay measures are NULL by rule. The five cause minutes sum to 100% per
  season in `vw_delay_cause_share`.
- **Like-for-like YoY.** 2026 On-Time and T-100 stop at August, so YoY compares
  M1–M8 only. It is a supporting slice, not the headline.
- **FAA snapshot.** The registry is a single current extract; deregistered aircraft
  appear only in `DEREG.txt`, so historical aircraft attributes are approximate.
- **Unknown members.** `UNK-UNK` and other `-1` keys are filtered inside every Gold
  view; they remain in the dimensions for audit but never appear in a ranking.
