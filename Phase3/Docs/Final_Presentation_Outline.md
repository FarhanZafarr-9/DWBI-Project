# Final Presentation Outline — Aviation Reliability & Performance

**Project:** Null Pointers — DL3004 Final Project  
**Format:** 12 slides, ~12 minutes plus questions  
**Rule:** every chart caption states its population — 25% flight sample, full T-100 demand,
or like-for-like Jan–Aug.  
**Format note:** Markdown is the source of truth; final deck: `Phase3/Presentation/Aviation_Reliability_and_Performance_Final_Presentation.pptx`, speaker notes: `Phase3/Presentation/Presentation_Prep_Guide.pdf`.

---

## Slide 1 — Title and thesis

- **What affects flight delays, and how does that affect passengers?**
- One warehouse, four facts, eight conformed dimensions, 20 months of data.
- Year-over-year is a supporting slice, not the headline.

**Visual:** title slide with project name and the thesis sentence.  
**Say:** “We built the warehouse in Phase 2; Phase 3 turns it into decisions.”

---

## Slide 2 — How the answer was made

- Raw → Bronze staging → Silver clean → `project_dw` → Gold views → Power BI.
- Four facts: flight, route-month demand, airport-hour weather, aircraft-route.
- Dimensions: Date, Time, Airline, Airport, Route, Aircraft, Flight Status, Weather Condition.
- **30 DQ checks: 30 pass, 0 warnings, 0 failures; 19 orphan checks all zero.**
- Partition pruning: 6,612 ms → 246 ms on the first baseline (warm run 404 → 133 ms).

**Visual:** architecture flow + DQ scorecard.  
**Say:** “The joins are only meaningful because keys and quality were enforced in Phase 2.”

---

## Slide 3 — Scope and KPI mapping

- 2025-01 to 2026-08 = **20 months**; weather ends 2025-08-27.
- Flight facts are a **25% deterministic sample** (`raw_id % 4 = 0`): 2,932,587 flights.
- Demand is full: 232,281 route-month rows. Weather: 171,047 local-hour rows.
- No fare data and no customer entity → Revenue = Passengers/Seats, Customers = Routes/Airports.
- Original proposal said one year / 15 airports; delivery is 20 months / 30 stations.

**Visual:** D2 mapping table and scope reconciliation.  
**Say:** “We upgraded the scope, and we never call the sampled flight table a full load.”

---

## Slide 4 — The effect: reliability varies

- July 2025 peaks at **21.52 dep / 17.51 arr** minutes; September troughs at 8.13 / 2.33.
- **51,610 cancelled** sampled flights (1.8%); January 2026 the worst month at 6,133.
- Evening departures (18:00–20:00) average ~23–24 min; 06:00 averages 4.13 min.
- Sunday 17.89 min and Monday 16.39 min are the worst weekdays.

**Visual:** dashboard Page 1 — monthly trend and cancellation column.  
**Say:** “Delays are not uniform; they cluster in summer, evenings, and the weekend bank.”

---

## Slide 5 — Cause 1: what the delay minutes are made of

| Season | Carrier | Weather | NAS | Security | Late aircraft |
|---|---:|---:|---:|---:|---:|
| Summer | 31.21% | 6.66% | 20.66% | 0.14% | **41.33%** |
| Winter | **35.49%** | **7.46%** | 19.46% | 0.14% | 37.44% |
| Fall | 32.61% | 4.56% | 24.32% | 0.12% | 38.39% |

- Late aircraft is the largest bucket in every season.
- Shares use cause minutes, excluding cancelled/diverted flights; each row sums to 100%.

**Visual:** 100% stacked column by season.  
**Say:** “The dominant problem is knock-on delay, which is a schedule-buffer problem.”

---

## Slide 6 — Cause 2: weather, hours, weekdays

- Precipitation hours: **27.87** min average departure delay; clear: 13.70 min.
- Visibility 13,322 m in precipitation vs 19,814 m clear; wind is not differentiating.
- NOAA ends 2025-08-27 → weather analysis is **2025 only, no weather YoY**.
- `is_peak` is not the worst slot: 20:00–21:00 are worse but flagged off-peak.

**Visual:** delay-vs-visibility scatter and hour line from dashboard Page 2.  
**Say:** “Weather is a small annual share but a strong conditional effect on bad days.”

---

## Slide 7 — Cause 3: aircraft and congestion

- 20+ year Bombardier group: **21.47** min avg dep delay; 0–4 year Boeing: 13.06 min.
- This is an association, confounded by airline and route mix — not a causal claim.
- Congestion uses **full T-100 `departures_performed`**, not raw sample counts.
- Hourly congestion carries `scale_factor = 4` so estimates cannot be quoted as totals.

**Visual:** age-band bar + airport demand map.  
**Say:** “FAA is one snapshot, so we cannot claim SCD history, only a cross-sectional link.”

---

## Slide 8 — Consequence: demand is concentrated

- LAX–JFK: **2,477,031 passengers** at **88.0%** load factor; JFK–LAX 86.5%.
- Top ten named routes carry ~2.0–2.5 M passengers each at 77–88% load factor.
- Whole-file totals: 845.2 M passengers in 2025, 563.7 M through Aug 2026 — not comparable years.
- `UNK-UNK` holds 14.8 M passengers from missing airport codes; excluded as an Unknown member.

**Visual:** top-route horizontal bar with load-factor labels.  
**Say:** “A reliability problem on one busy route touches millions of passengers.”

---

## Slide 9 — Consequence: busy routes are not always reliable

- ATL–MCO / MCO–ATL combine ~2.28 M passengers per direction with weak on-time rates.
- ATL–MCO June 2025: **41.5%** on-time, 31.72 min avg dep delay.
- ATL–MCO July 2026: 57.4% on-time, 33.74 min avg dep delay.
- Each cross-fact cell has only 90–141 sampled flights — directional, not precise.

**Visual:** dashboard Page 3 quadrant — passengers vs on-time %.  
**Say:** “Top-right is where operations and commercial impact overlap.”

---

## Slide 10 — Supporting slice: like-for-like YoY

| Jan–Aug | Avg dep delay | Avg arr delay |
|---|---:|---:|
| 2025 | 14.05 | 9.13 |
| 2026 | 15.18 | 9.04 |
| Change | **+1.13 min** | −0.09 min |

- Departure delay is slightly worse; arrival delay is effectively flat.
- Consistent with time being absorbed on the ground, not in the air.
- 2026 ends in August, so only M1–M8 is compared.

**Visual:** two-bar comparison with the Jan–Aug label.  
**Say:** “This supports the story but does not replace the factor analysis.”

---

## Slide 11 — Decision: three actions

1. **Protect ATL–MCO / MCO–ATL evening rotations** — high volume, 84–90% load factor, some of the worst on-time rates.
2. **Add turn buffer in the 18:00–20:00 bank** — target the 37.4–41.3% late-aircraft share.
3. **Pre-position staff on forecast precipitation days** — 27.87 vs 13.70 min average departure delay.

**Visual:** dashboard Page 3 recommendation card and action list.  
**Say:** “Each action names the population, the metric and the expected mechanism.”

---

## Slide 12 — Limitations and handover

- Flight counts are a 25% sample; T-100 demand, dimensions and weather are full.
- No fare data, no customer entity, no monetary loss estimate.
- Weather is 2025-only; aircraft attributes are a single FAA snapshot.
- Unknown members are filtered from all Gold views but retained for audit.
- Deliverables: analytical SQL, OLAP SQL, views, indexing report, three-page dashboard, two insight reports, this outline.

**Visual:** summary checklist.  
**Say:** “The honest limitations are part of the answer, not an apology.” → **Q&A**

---

## Build notes

- Use the built dashboard screenshots in `Phase3/PowerBI_Dashboard/Screenshots/` for slides 4, 6, 8 and 9; the build spec is `Dashboard_Specification.md`.
- Keep the 25% sample label on every flight-based slide; keep “2025 only” on every weather slide.
- Source numbers: `Phase3/Docs/Delay_Factor_Insights.md`, `Passenger_Impact_Insights.md`,
  `Indexing_Performance_Report.md`, `reference.md`.
