# Phase 2 Fixes — Commit Plan

**DL3004 Final Project | Null Pointers**
**Source:** `New Files/Phase2_Gaps_Checklist.md`
**Scope:** Phase 2 gap closure only — 14 commits. Phase 3 deliverables are tracked separately.

> Farhan is intentionally limited to **2 commits** because he has already made most of the existing commits. The remaining 12 are distributed across the other three members based on the areas discussed.

---

## Commit table

| # | Suggested commit | Gaps | Feasible without full dataset? | Suggested teammate |
|---:|---|---|---|---|
| 1 | `docs: record D1–D4 decisions and gap status` | D1–D4 | **Yes** | **Farhan** (1/2) |
| 2 | `fix(phase2): renumber scripts for true run order` | X4 + G4 | **Yes** | Haris Hassaan |
| 3 | `fix(phase2): relocate Python ETL to Phase2/etl_python` | G5 | **Yes** | Muhammad Zuraiz Anjum |
| 4 | `fix(phase2): use repo-relative CSV paths` | G6 | **Yes** | Zoraiz Rizwan |
| 5 | `feat(phase2): add plain performance baseline copy` | G3 | **Partly** — sample only | Muhammad Zuraiz Anjum |
| 6 | `fix(phase2): apply flight fact load decision` | G1 | **Yes** — 25% sample (`raw_id % 4 = 0`) applied in `07_fact_loads.sql` | **Farhan** (2/2) |
| 7 | `fix(phase2): correct reconciliation check and add measure check` | G2 | **Yes** — also recovers delay measures dropped by an integer-only regex | Haris Hassaan |
| 8 | `fix(phase2): complete audit log and re-run safety` | X6 | **Yes** | Zoraiz Rizwan |
| 9 | `docs(phase2): add medallion layer mapping` | G8 | **Yes** | Haris Hassaan |
| 10 | `docs(phase2): add scope errata and thesis note` | X5 | **Yes** | Muhammad Zuraiz Anjum |
| 11 | `docs(phase2): record KPI mapping decision` | G10 | **Yes** | Zoraiz Rizwan |
| 12 | `docs(phase2): verify hierarchies and add ROLLUP/CUBE smoke tests` | G9 | **Yes** | Muhammad Zuraiz Anjum |
| 13 | `feat(phase2): add Unknown-member filters in reporting views` | G7 | **Yes** | Zoraiz Rizwan |
| 14 | `feat(phase2): add factor-analysis views — weather, causes, congestion` | X1 + X2 + X3 | **Yes** — uses existing weather + sampled flights | Muhammad Zuraiz Anjum |

---

## Distribution

| Member | Commits |
|---|---:|
| Farhan | 2 |
| Haris Hassaan | 3 |
| Muhammad Zuraiz Anjum | 5 |
| Zoraiz Rizwan | 4 |
| **Total** | **14** |

---

## Notes

- Decisions are settled: **D1 = 25% sample**, so **#6** is done in SQL without a full load; **#5** uses that sample for the baseline.
- **#14** is the only item that spills into Phase 3 view work. Keep it here as gap closure, or move it to the Phase 3 SQL batch for a stricter split.
- X1, X2 and X3 are bundled into one commit to stay at 14. Split them into three commits if you want to reach 16.
- This file records suggested ownership only; Farhan makes the actual commits from the shared environment.
