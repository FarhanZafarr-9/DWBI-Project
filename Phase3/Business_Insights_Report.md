# Business Insights Report — Aviation Reliability & Performance

**Project:** Null Pointers — DL3004 Final Project  
**Scope:** Phase 3 OLAP analytics, performance optimisation and BI dashboard  
**Format note:** this Markdown file is the source-of-truth outline for the PDF report. The
PDF is generated from it later; no PDF is committed.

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

---

## Report outline

The remaining sections are built from the Phase 3 views and queries. Each insight will
cite the view or query it came from, and every chart caption will state the 25% sample
or the like-for-like period used.

1. KPI mapping decision (the handout's Revenue / Orders / Customers / Channel labels)
2. Thesis: factors → delays → passenger impact
3. Delay-cause analysis by season
4. Weather, congestion and aircraft-age factors
5. Demand versus reliability
6. Like-for-like YoY (supporting slice only)
7. Dashboard walkthrough
8. Limitations and caveats
