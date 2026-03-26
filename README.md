# Ecommerce OLTP — Simulated Retail Database

A production-grade PostgreSQL 16 simulation of Amazon's Retail & E-Commerce OLTP system.  
Covers **US + India** markets across **58 tables**, **5 schemas**, and **500,000+ rows** of logically connected data.

---

## 🚀 Quick Start

```bash
# 1. Clone the repo
git clone <your-repo-url>
cd amazon-oltp

# 2. Start everything (PostgreSQL + Seeder + pgAdmin)
docker-compose up

# That's it. Watch the logs as data seeds automatically.
```

### What happens on `docker-compose up`
1. **PostgreSQL 16** starts and runs all `init/` SQL files (schema creation)
2. **Seeder container** connects and populates all 58 tables in dependency order
3. A **summary report** prints row counts, KPIs, and data quality checks
4. PostgreSQL stays running and accessible on `localhost:5432`

> Total seeding time: ~10–15 minutes (medium volume: 5K–10K rows per core table)

---

## 🔌 Connection Details

| Tool | URL / Host | Credentials |
|---|---|---|
| psql | `localhost:5432` | `amazon_user` / `amazon_pass` |
| DB name | `amazon_oltp` | — |

```bash
# Direct psql connection
psql -h localhost -p 5432 -U amazon_user -d amazon_oltp
```

---

## 🗂️ Project Structure

```
amazon-oltp/
├── docker-compose.yml          # One-command launcher
├── .env                        # DB + pgAdmin credentials
├── Dockerfile.seed             # Python seeder container
├── init/                       # SQL schema files (auto-run by Postgres)
│   ├── 01_extensions.sql       # uuid-ossp, pg_stat_statements
│   ├── 02_schemas.sql          # 5 schema namespaces
│   ├── 03_core_tables.sql      # Reference & master data (10 tables)
│   ├── 04_catalog_tables.sql   # Products & listings (12 tables)
│   ├── 05_seller_tables.sql    # Seller & vendor management (9 tables)
│   ├── 06_orders_tables.sql    # Customers, orders, payments (18 tables)
│   └── 07_fulfillment_tables.sql  # Inventory & logistics (14 tables)
├── seed/                       # Python data generator
│   ├── run_all.py              # Main orchestrator
│   ├── seed_core.py
│   ├── seed_catalog.py
│   ├── seed_sellers.py
│   ├── seed_orders.py
│   ├── seed_fulfillment.py
│   ├── db.py                   # Shared DB connection helper
│   └── requirements.txt
├── summary/
│   └── summary.sql             # KPI queries + row counts + data quality
└── docs/
    └── SCHEMA_GUIDE.md         # Full schema documentation
```

---

## 📊 Data Volume

| Domain | Key Tables | ~Rows |
|---|---|---|
| Core | countries, regions, cities, categories, FCs | 2 / 25 / 65 / 160 / 15 |
| Catalog | products, variants, images, reviews, deals | 10K / 25K / 30K / 50K / 5K |
| Seller | sellers, listings, disbursements, vendors, POs | 2K / 20K / 8K / 200 / 3K |
| Orders | customers, orders, order_items, payments, returns | 10K / 50K / 150K / 50K / 10K |
| Fulfillment | inventory, transactions, shipments, tracking | 50K / 100K / 50K / 200K |

**Total: ~900,000+ rows across 58 tables**

---

## 🏗️ Schema Overview

### `core` — Reference & Master Data
Foundation tables shared across all domains.

### `catalog` — Products & Listings
Everything about what Amazon sells: ASINs, variants, images, pricing, reviews, Q&A, deals.

### `seller` — Seller & Vendor Management
Third-party sellers (3P), first-party vendors (1P), listings, Buy Box, fees, disbursements.

### `orders` — Customers, Orders & Payments
Customer accounts, order lifecycle, payments, returns, refunds, CS cases, wishlists.

### `fulfillment` — Inventory & Logistics
FC inventory, inbound shipments, outbound shipments, tracking, delivery routes.

---

## 📐 Design Decisions

| Decision | Choice | Reason |
|---|---|---|
| PK naming | `order_id`, `customer_id` (domain-prefixed) | Unambiguous joins in DW |
| Timestamps | All tables have `created_at` + `updated_at` | CDC / incremental ETL ready |
| Auto-update | `updated_at` trigger on every table | No manual maintenance |
| Soft deletes | `is_active` / `is_deleted` flags | Mirrors real OLTP behavior |
| Money | `NUMERIC(15,2)` + `currency_code` | Multi-currency DW ready |
| Status history | `order_status_history` event log | SCD Type 2 friendly |
| Regions | US + India | Covers Amazon's two largest markets |

---

## 🔄 Data Warehouse Readiness

This OLTP is designed to feed downstream DW pipelines:

```
OLTP (this repo)
    └── Airflow / dbt / Spark ETL
            └── Star Schema DW
                    ├── dim_customer
                    ├── dim_product
                    ├── dim_seller
                    ├── dim_date
                    ├── dim_fulfillment_center
                    ├── fact_orders
                    ├── fact_inventory
                    └── fact_shipments
```

Key patterns for incremental loads:
- Use `updated_at` for CDC watermarks
- Use `order_status_history` for SCD Type 2 order dimensions
- Use `inventory_transaction` as an append-only fact table
- Use `shipment_tracking` for event-grain delivery facts

---

## 🛑 Stopping & Resetting

```bash
# Stop all containers (preserves data)
docker-compose stop

# Stop and remove containers + volumes (full reset)
docker-compose down -v

# Restart fresh from scratch
docker-compose down -v && docker-compose up
```

---

## 📖 Documentation

See [`docs/SCHEMA_GUIDE.md`](docs/SCHEMA_GUIDE.md) for:
- Full table-by-table documentation
- Column definitions and constraints
- Entity relationship descriptions
- Sample queries for each domain
