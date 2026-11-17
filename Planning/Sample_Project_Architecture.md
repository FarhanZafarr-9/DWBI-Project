# Sample Project Architecture Diagram

End-to-end data warehouse architecture: sources → bronze → silver → dimensional DW → gold marts → analytics/BI, with orchestration, audit and lineage running alongside.

## Overview Flow

```
1. Data Sources
      ↓
2. Pipeline Orchestration (Ingest → Validate → Transform → Load → Marts → Test → Log)
      ↓
3. Bronze (raw)
      ↓
4. Data Quality & Validation ──Invalid──▶ Reject / Quarantine
      │ Valid
      ▼
5. Silver (cleaned)
      ↓
   SCD Processing
      ↓
6. Dimensional Data Warehouse (dimensions + facts)
      ├──▶ 7. Warehouse Performance
      ├──▶ 8. Gold (data marts) ──▶ 9. Analytics & BI
      └──▶ 10. Audit, Monitoring & Reconciliation

11. Metadata & Data Lineage (tracks Source → Bronze → Silver → DW → Gold → Power BI)
```

---

## 1. Multiple Data Sources

| Source | Examples |
|--------|----------|
| REST API / Web Service | Exchange rates, external data |
| CSV / Excel Files | Customers, products |
| Transactional Database | PostgreSQL / MySQL; orders, transactions |
| JSON Files | Promotions, events |
| Other Systems | Inventory, branch systems |

## 2. Pipeline Orchestration

Sequential steps:

1. Ingest Sources
2. Validate
3. Transform
4. Load Dimensions
5. Load Facts
6. Build Marts
7. Test & Reconcile
8. Log Run

*Ingest Sources feeds the Bronze layer; Log Run feeds the ETL Run Log (section 10).*

## 3. Bronze Layer – Raw / Landing

- Raw Orders
- Raw Customer Data
- Raw Product Data
- Raw API / JSON Data
- **Ingestion Metadata:** Batch ID, Source, Loaded At

## 4. Data Quality & Validation

Sequential checks:

1. NULL Checks
2. Data Type Checks
3. Duplicate Detection
4. Business Rule Checks
5. Referential Checks

Outcome: **Valid** → Silver layer; **Invalid** → Reject / Quarantine.

### Reject / Quarantine

1. Invalid Records
2. Rejection Reason
3. Source + Batch ID
4. Rejected Timestamp

## 5. Silver Layer – Cleaned / Standardized

1. Data Cleaning
2. Standardization
3. Deduplication
4. Business Transformations
5. Incremental Load Logic (watermark / last updated)

### SCD Processing

*Detect Dimension Change* branches into:

| Type | Behavior |
|------|----------|
| SCD Type 1 | Overwrite attribute |
| SCD Type 2 | Expire old row + insert new row |

## 6. Dimensional Data Warehouse

**Late-Arriving Data Handling:** Unknown Member / Deferred Update

### Dimensions

| Dimension | Notes |
|-----------|-------|
| Dim Date | |
| Dim Customer | Surrogate key, SCD Type 1 & 2 |
| Dim Product | Surrogate key |
| Dim Region | |
| Dim Channel | |

### Fact Tables

| Fact | Type |
|------|------|
| Fact Promotions | Factless fact |
| Fact Sales | Incremental load |
| Fact Inventory | Periodic snapshot |

## 7. Warehouse Performance

1. Fact Table Partitioning (date / month / year)
2. Indexes (FK / date / common filters)
3. EXPLAIN ANALYZE
4. Performance Comparison

## 8. Gold Layer – Data Marts

- Product Mart
- Sales Mart
- Customer Mart
- Inventory Mart
- Aggregated / Materialized Views

## 9. Analytics & BI

1. Analytical SQL
2. OLAP – ROLLUP / CUBE
3. Window Functions
4. Power BI Dashboard
5. Business Decisions

## 10. Audit, Monitoring & Reconciliation

1. ETL Run Log
2. Rows Read
3. Inserted / Updated
4. Rejected Rows
5. Source vs DW Reconciliation
6. Pipeline Status

## 11. Metadata & Data Lineage

Lineage chain:

```
Source → Bronze → Silver → DW → Gold → Power BI
```

---

## Connections Summary

| From | To |
|------|----|
| Data Sources | Ingest Sources (2) |
| Ingest Sources | Bronze (3) |
| Bronze | Data Quality & Validation (4) |
| Data Quality (Valid) | Silver (5) |
| Data Quality (Invalid) | Reject / Quarantine |
| Silver | SCD Processing, Dimensional DW (6) |
| SCD Type 1 / Type 2 | Dimensions |
| Dimensions | Fact Tables |
| Late-Arriving Data Handling | Dimensions, Fact Tables |
| Dimensional DW | Warehouse Performance (7), Gold (8), Audit (10) |
| Gold | Analytics & BI (9) |
| Log Run (2) | ETL Run Log (10) |
| Rejected Rows / ETL Run Log | Source vs DW Reconciliation |
| Source, Bronze, Silver, DW, Gold, Power BI | Metadata & Lineage (11), dotted lines |
