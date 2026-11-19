# Passenger Impact Insights — How Delays Affect Passengers

**Project:** Null Pointers — DL3004 Final Project  
**Scope:** Phase 3 consequence analysis — demand, reliability, like-for-like YoY, decisions  
**Evidence:** `Phase3/01_analytical_queries.sql` (Q8, Q9, Q1),
`Phase3/03_reporting_views.sql`, `reference.md`  
**Format note:** Markdown is the source of truth; generated PDF: `Phase3/Reports/Passenger_Impact_Insights.pdf`.

---

## 1. Headline

Demand is concentrated on a small set of high-load routes: the top ten in the full T-100
fact each carry roughly **2.0–2.5 M passengers** at **77–88% load factor**. Reliability on
those same routes is not uniformly good — the highest-demand route-month slices include
on-time rates as low as **41.5%** in the sampled flight fact. That gap is the commercial
consequence of the delay factors in `Delay_Factor_Insights.md`.

There is **no fare data and no customer entity** in the sources, so the handout's Revenue
and Customers KPIs are represented by **Passengers / Seats** and **Routes / Airports
served** (decision D2). Year-over-year change is a supporting slice only, and it compares
**January–August on both sides**.

---

## 2. Demand concentration — full T-100 fact

Source: Q8 in `01_analytical_queries.sql`. These are full measures, not the 25% flight
sample. `UNK-UNK` (14.8 M passengers from 261 rows with missing airport codes) is excluded
as an Unknown member, not treated as a real route.

| Route | Passengers | Seats | Departures | Load factor |
|---|---:|---:|---:|---:|
| LAX–JFK | 2,477,031 | 2,814,557 | 16,607 | **88.0%** |
| JFK–LAX | 2,451,145 | 2,834,567 | 16,724 | 86.5% |
| LAX–SFO | 2,346,434 | 2,840,446 | 19,923 | 82.6% |
| SFO–LAX | 2,304,317 | 2,844,237 | 19,990 | 81.0% |
| ATL–MCO | 2,276,245 | 2,686,451 | 13,686 | 84.7% |
| ORD–LGA | 2,270,785 | 2,685,116 | 18,395 | 84.6% |
| LGA–ORD | 2,265,784 | 2,687,995 | 18,416 | 84.3% |
| MCO–ATL | 2,258,402 | 2,683,540 | 13,665 | 84.2% |

Whole-file totals are **845.2 M passengers in 2025** and **563.7 M in 2026 through August**.
These are not comparable as full years; the like-for-like comparison is in §4.

---

## 3. High demand / low reliability — the cross-fact join

Source: Q9 in `01_analytical_queries.sql`. Demand is aggregated from the **full** monthly
T-100 fact; reliability comes from the **25% sampled** flight fact. Both are reduced to
(year, month, route, airline) through the conformed Date, Route and Airline dimensions
before joining — the flight fact stores actual dates while route demand stores the first
day of the month, so `date_key` cannot be joined directly.

| Route | Year–Month | Passengers | Load factor | Sampled flights | On-time % | Avg dep delay |
|---|---|---:|---:|---:|---:|---:|
| ATL–MCO | 2026-05 | 90,174 | 89.7% | 131 | 72.5 | 18.25 |
| MCO–ATL | 2026-05 | 89,674 | 90.3% | 120 | 74.2 | 20.44 |
| ATL–MCO | 2026-03 | 87,195 | 87.5% | 124 | 66.9 | 18.49 |
| MCO–ATL | 2026-03 | 86,793 | 87.7% | 130 | 78.5 | 16.51 |
| ATL–MCO | 2025-06 | 84,301 | 87.7% | 94 | **41.5** | 31.72 |
| ATL–MCO | 2026-07 | 83,336 | 89.9% | 122 | 57.4 | 33.74 |
| MCO–ATL | 2025-06 | 82,939 | 86.7% | 138 | 60.9 | **42.84** |
| ATL–MCO | 2025-07 | 83,005 | 87.6% | 141 | 56.7 | 34.51 |

**Reading.** The ATL–MCO / MCO–ATL pair is the clearest improvement opportunity: high
passenger volume, high load factor, and some of the lowest on-time rates in the sample.
The summer months (June–July) are consistently worse than spring. On-time % here counts
completed flights with arrival delay under 15 minutes; cancelled and diverted flights are
excluded from that denominator.

**Caution.** Each route-month cell has only 90–141 sampled flights, so a single digit
percentage move is noise. Use this ranking to pick routes to investigate, not to claim a
precise on-time rate.

---

## 4. Like-for-like YoY — supporting slice

Source: Q1 in `01_analytical_queries.sql`; months 1–8 only on both sides because 2026
On-Time data ends in August. Never compare full-year 2025 with partial-year 2026.

| Window | Avg dep delay | Avg arr delay |
|---|---:|---:|
| 2025, Jan–Aug | 14.05 | 9.13 |
| 2026, Jan–Aug | 15.18 | 9.04 |
| Change | **+1.13 min** | −0.09 min |

Departure delay is slightly worse in 2026 while arrival delay is effectively flat, which
suggests more time is absorbed on the ground rather than in the air. This is a supporting
slice; it does not replace the factor analysis.

---

## 5. Decisions management can take

1. **Target the ATL–MCO / MCO–ATL pair first.** It carries ~2.28 M passengers per direction
   at 84–85% load factor, and its summer route-month slices fall to 41.5–60.9% on-time.
   A reliability fix there touches more passengers than the same fix on a thin route.
2. **Protect the evening bank.** Departure delay rises from ~4–6 minutes at 06:00–08:00 to
   ~23–24 minutes at 18:00–20:00. Adding turn buffer in the evening should reduce the
   late-aircraft share, which is the largest cause bucket (37.4–41.3%).
3. **Watch weather days, not annual weather averages.** Precipitation hours average 27.87
   minutes of departure delay versus 13.70 in clear conditions. Pre-positioning staff and
   gates on forecast precipitation days has a bigger passenger payoff than a uniform
   policy.

---

## 6. Limitations

- Flight counts and on-time percentages are from the 25% sample; route passenger totals
  are full T-100 measures. Every chart must say which population it uses.
- No fare, revenue or customer data exists, so this report cannot quantify monetary loss
  or passenger rebooking; it uses passengers and seats as the closest measures.
- `UNK-UNK` is filtered from rankings; the 14.8 M passengers it holds are excluded, not lost.
- YoY is Jan–Aug only and is a supporting slice, not the headline.
- Route-month on-time rates use small sampled denominators; treat them as directional.
