# DL3004 Final Project

## Phase 3 – OLAP Analytics, Performance Optimization & BI Dashboard

---

## Objective

Students turn their warehouse into a decision-support system.

## Aligned Labs

- Lab 1: Analytical SQL
- Lab 4: OLAP
- Lab 9–12 concepts

---

## 1. Analytical SQL Layer

Students create queries using:

**Aggregations**

- `SUM`
- `AVG`
- `COUNT`

**Example: Monthly Revenue**

| Month | Revenue | Growth |
|-------|---------|--------|
| ...   | ...     | ...    |

### OLAP Queries

Must include:

#### ROLLUP

Example hierarchy:

```
Region
  ↓
Category
  ↓
Product
```

Output:

- Product Revenue
- Category Total
- Region Total
- Grand Total

#### CUBE

Example: **Region × Channel**

---

## 2. Create Reporting Views

Students create:

- `vw_monthly_sales`
- `vw_customer_analysis`
- `vw_product_performance`

---

## 3. Query Optimization

Students perform:

1. **Before:** `EXPLAIN ANALYZE`
2. **Create indexes:** `CREATE INDEX`
3. **After:** `EXPLAIN ANALYZE`

Compare:

- Execution time
- Query cost

---

## 4. Power BI Dashboard

Connect Power BI to the warehouse.

### Dashboard Requirements

**Page 1: Executive Overview**

- Revenue KPI
- Orders KPI
- Customers KPI
- Sales trend

**Page 2: Detailed Analysis**

- Product analysis
- Regional analysis
- Customer segmentation

**Page 3: Decision Page**

Students answer:

> "Based on the dashboard, what decision should management take?"

Example: *Increase marketing investment in Electronics category because revenue grew 35%.*

---

## Phase 3 Deliverables

| # | Deliverable | Format |
|---|-------------|--------|
| 1 | Analytical SQL Queries | SQL |
| 2 | OLAP Queries | SQL |
| 3 | Reporting Views | SQL |
| 4 | Indexing Report | PDF |
| 5 | Power BI Dashboard | PBIX |
| 6 | Dashboard Screenshots | PDF |
| 7 | Business Insights Report | PDF |
| 8 | Final Presentation | PPT |

---

## Phase 3 Marks: 30%

| Component | Marks |
|-----------|------:|
| Analytical SQL | 10 |
| OLAP Implementation | 5 |
| Dashboard | 10 |
| Business Insights | 5 |
| **Total** | **30** |

---

## Final Project Overall Evaluation

| Phase | Weight |
|-------|-------:|
| Phase 1: Design | 30% |
| Phase 2: Implementation | 40% |
| Phase 3: Analytics & BI | 30% |
| **Total** | **100%** |
