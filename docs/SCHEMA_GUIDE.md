# Amazon OLTP — Complete Schema Guide

This document is the authoritative reference for every table, column, constraint, and relationship in the Amazon OLTP database. It is intended for data engineers, analysts, and developers building downstream pipelines or querying the database directly.

---

## Table of Contents

1. [Database Overview](#1-database-overview)
2. [Design Principles](#2-design-principles)
3. [Schema: core](#3-schema-core)
4. [Schema: catalog](#4-schema-catalog)
5. [Schema: seller](#5-schema-seller)
6. [Schema: orders](#6-schema-orders)
7. [Schema: fulfillment](#7-schema-fulfillment)
8. [Cross-Schema Relationships](#8-cross-schema-relationships)
9. [CDC & Incremental Load Strategy](#9-cdc--incremental-load-strategy)
10. [Sample Queries](#10-sample-queries)
11. [Data Warehouse Mapping](#11-data-warehouse-mapping)

---

## 1. Database Overview

| Property | Value |
|---|---|
| Database engine | PostgreSQL 16 |
| Total schemas | 5 (core, catalog, seller, orders, fulfillment) |
| Total tables | 58 |
| Total rows (approx) | 900,000+ |
| Markets | United States (USD), India (INR) |
| Primary key style | Domain-prefixed serial integer (e.g. `order_id`, `customer_id`) |
| Timestamps | Every table has `created_at TIMESTAMPTZ` and `updated_at TIMESTAMPTZ` |
| CDC triggers | `updated_at` auto-updates on every UPDATE via `update_updated_at()` trigger |

---

## 2. Design Principles

### 2.1 Primary Keys
All tables use `SERIAL` (integer) primary keys with domain-prefixed names. This avoids ambiguous `id` columns and makes joins readable without aliases.

```sql
-- Clear and unambiguous
SELECT o.order_id, c.customer_id, p.product_id
FROM orders.order o
JOIN orders.customer c ON c.customer_id = o.customer_id
JOIN catalog.product p ON p.product_id = oi.product_id
```

### 2.2 Timestamps for CDC
Every table has:
- `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()` — set once on insert, never changes
- `updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()` — auto-updated by trigger on every UPDATE

Use `updated_at > :last_watermark` as your incremental load filter in Airflow/dbt.

### 2.3 Soft Deletes
Records are never hard-deleted. Instead:
- Most tables have `is_active BOOLEAN NOT NULL DEFAULT TRUE`
- Some tables (e.g. reviews) use `is_deleted BOOLEAN NOT NULL DEFAULT FALSE`
- This preserves referential integrity and enables historical analysis

### 2.4 Multi-Currency
All monetary columns are `NUMERIC(15,2)` and paired with a `currency_code CHAR(3)` column. Never aggregate money across currencies — always filter or convert using `core.currency.usd_rate` first.

### 2.5 Status Columns
Status columns use `VARCHAR` with CHECK constraints listing all valid states. This is intentional — it is more readable than integer enums and PostgreSQL optimises short varchars efficiently.

### 2.6 Back-filled Foreign Keys
Some FKs could not be declared at table creation time due to schema ordering (e.g. `catalog.product_review.customer_id` references `orders.customer` which is created later). These are added via `ALTER TABLE ... ADD CONSTRAINT` at the end of `06_orders_tables.sql`.

---

## 3. Schema: core

The `core` schema contains all reference and master data shared across domains. These tables are seeded once and rarely change.

### 3.1 core.country

Stores the two markets: United States (US) and India (IN).

| Column | Type | Notes |
|---|---|---|
| `country_id` | SERIAL PK | |
| `country_code` | CHAR(2) UNIQUE | ISO 3166-1 alpha-2 |
| `country_name` | VARCHAR(100) | |
| `currency_code` | CHAR(3) | USD or INR |
| `is_active` | BOOLEAN | |
| `created_at` | TIMESTAMPTZ | |
| `updated_at` | TIMESTAMPTZ | Auto-updated by trigger |

### 3.2 core.region

US states and Indian states/territories.

| Column | Type | Notes |
|---|---|---|
| `region_id` | SERIAL PK | |
| `country_id` | INT FK → core.country | |
| `region_code` | VARCHAR(10) | e.g. CA, MH |
| `region_name` | VARCHAR(100) | e.g. California, Maharashtra |
| `is_active` | BOOLEAN | |

### 3.3 core.city

Major cities within each region. Used for customer addresses and fulfillment center locations.

| Column | Type | Notes |
|---|---|---|
| `city_id` | SERIAL PK | |
| `region_id` | INT FK → core.region | |
| `city_name` | VARCHAR(100) | |
| `postal_code` | VARCHAR(20) | Representative postal code |
| `is_active` | BOOLEAN | |

### 3.4 core.category

Two-level product category tree. Level 1 = root categories (Electronics, Books, etc.). Level 2 = subcategories (Smartphones, Laptops, etc.).

| Column | Type | Notes |
|---|---|---|
| `category_id` | SERIAL PK | |
| `parent_id` | INT FK → core.category | NULL for root categories |
| `category_name` | VARCHAR(150) | |
| `category_slug` | VARCHAR(150) UNIQUE | URL-friendly identifier |
| `level` | SMALLINT | 1 = root, 2 = subcategory |
| `is_active` | BOOLEAN | |

**Self-join example:**
```sql
SELECT child.category_name AS subcategory, parent.category_name AS category
FROM core.category child
JOIN core.category parent ON parent.category_id = child.parent_id
WHERE child.level = 2;
```

### 3.5 core.fulfillment_center

Amazon's physical warehouse and delivery infrastructure (US + India).

| Column | Type | Notes |
|---|---|---|
| `fc_id` | SERIAL PK | |
| `fc_code` | VARCHAR(10) UNIQUE | e.g. BFI4, MUM1 |
| `fc_name` | VARCHAR(150) | |
| `fc_type` | VARCHAR(50) | sortation / fulfillment / delivery_station / returns / fresh |
| `city_id` | INT FK → core.city | |
| `country_id` | INT FK → core.country | |
| `address_line1` | VARCHAR(255) | |
| `total_sqft` | INT | Square footage |
| `is_active` | BOOLEAN | |

### 3.6 core.carrier

Shipping carriers used for both inbound and outbound logistics.

| Column | Type | Notes |
|---|---|---|
| `carrier_id` | SERIAL PK | |
| `carrier_code` | VARCHAR(20) UNIQUE | e.g. AMZL, FEDEX, DELHIVERY |
| `carrier_name` | VARCHAR(100) | |
| `carrier_type` | VARCHAR(30) | amazon / third_party / postal |
| `country_id` | INT FK → core.country | NULL = global |
| `is_active` | BOOLEAN | |

### 3.7 core.currency

Exchange rates for USD and INR.

| Column | Type | Notes |
|---|---|---|
| `currency_id` | SERIAL PK | |
| `currency_code` | CHAR(3) UNIQUE | USD, INR |
| `currency_name` | VARCHAR(50) | |
| `symbol` | VARCHAR(5) | $, ₹ |
| `usd_rate` | NUMERIC(12,6) | 1.0 for USD; ~0.012 for INR |
| `is_active` | BOOLEAN | |

### 3.8 core.payment_method_ref

Reference table for payment method types. Some methods are country-specific (UPI, COD = India only).

| Column | Type | Notes |
|---|---|---|
| `payment_method_ref_id` | SERIAL PK | |
| `method_code` | VARCHAR(30) UNIQUE | e.g. UPI, CREDIT_CARD, COD |
| `method_name` | VARCHAR(100) | |
| `country_id` | INT FK → core.country | NULL = available globally |
| `is_active` | BOOLEAN | |

### 3.9 core.address_type

Four address types: home, work, fc (fulfillment center), warehouse.

### 3.10 core.warehouse_zone & core.storage_bin

Physical layout within each FC. Zones have types (receiving, storage, picking, packing, shipping, returns). Each zone has multiple bins with capacity.

---

## 4. Schema: catalog

The `catalog` schema covers everything about what Amazon sells — product definitions, variants, pricing, images, reviews, and deals.

### 4.1 catalog.brand

| Column | Type | Notes |
|---|---|---|
| `brand_id` | SERIAL PK | |
| `brand_name` | VARCHAR(200) | |
| `brand_slug` | VARCHAR(200) UNIQUE | |
| `country_id` | INT FK → core.country | Brand's home country |
| `is_registered` | BOOLEAN | TRUE = enrolled in Brand Registry |
| `is_active` | BOOLEAN | |

### 4.2 catalog.product

The master product catalog. Each row represents an ASIN (Amazon Standard Identification Number).

| Column | Type | Notes |
|---|---|---|
| `product_id` | SERIAL PK | |
| `asin` | CHAR(10) UNIQUE | 10-character Amazon identifier |
| `parent_asin` | CHAR(10) | For variant children — links to parent ASIN |
| `product_title` | VARCHAR(500) | Full listing title |
| `brand_id` | INT FK → catalog.brand | |
| `category_id` | INT FK → core.category | Leaf-level category |
| `product_type` | VARCHAR(30) | simple / variant_parent / variant_child / bundle |
| `model_number` | VARCHAR(100) | Manufacturer model number |
| `item_weight_grams` | INT | Dimensional weight for shipping |
| `length_cm / width_cm / height_cm` | NUMERIC(8,2) | Package dimensions |
| `is_hazmat` | BOOLEAN | Hazardous materials flag |
| `is_adult` | BOOLEAN | Age-restricted content |
| `is_active` | BOOLEAN | |

### 4.3 catalog.product_variant

Size/color/style variants of parent products.

| Column | Type | Notes |
|---|---|---|
| `variant_id` | SERIAL PK | |
| `product_id` | INT FK → catalog.product | Parent product |
| `sku` | VARCHAR(100) UNIQUE | Seller-assigned identifier |
| `variant_name` | VARCHAR(200) | e.g. "128GB / Black" |
| `color / size / style` | VARCHAR(50) | Variant dimensions |
| `barcode_upc / barcode_ean` | VARCHAR(20) | Physical product barcodes |
| `is_active` | BOOLEAN | |

### 4.4 catalog.product_image

Multiple images per product (main, lifestyle, infographic, etc.).

| Column | Type | Notes |
|---|---|---|
| `image_id` | SERIAL PK | |
| `product_id` | INT FK → catalog.product | |
| `image_url` | VARCHAR(500) | S3/CDN URL |
| `image_type` | VARCHAR(20) | main / pt01 / pt02 / pt03 / lifestyle / infographic |
| `sort_order` | SMALLINT | Display order (1 = main image) |
| `is_active` | BOOLEAN | |

### 4.5 catalog.product_attribute

Key-value store for product specifications (Material, Connectivity, Warranty, etc.).

| Column | Type | Notes |
|---|---|---|
| `attribute_id` | SERIAL PK | |
| `product_id` | INT FK → catalog.product | |
| `attribute_name` | VARCHAR(100) | e.g. "Battery Life" |
| `attribute_value` | TEXT | e.g. "20 hours" |

### 4.6 catalog.product_pricing

Current and historical price records. The `is_current = TRUE` flag identifies the active price.

| Column | Type | Notes |
|---|---|---|
| `pricing_id` | SERIAL PK | |
| `product_id` | INT FK → catalog.product | |
| `seller_id` | INT FK → seller.seller | NULL = Amazon 1P price |
| `currency_code` | CHAR(3) | USD or INR |
| `list_price` | NUMERIC(15,2) | Original / MSRP price |
| `sale_price` | NUMERIC(15,2) | Current selling price |
| `cost_price` | NUMERIC(15,2) | Amazon's cost (1P only) |
| `effective_from` | TIMESTAMPTZ | Price valid from |
| `effective_to` | TIMESTAMPTZ | NULL = currently active |
| `is_current` | BOOLEAN | TRUE = active price |

### 4.7 catalog.product_review

Customer product reviews. `is_verified_purchase` indicates the reviewer actually bought the product.

| Column | Type | Notes |
|---|---|---|
| `review_id` | SERIAL PK | |
| `product_id` | INT FK → catalog.product | |
| `customer_id` | INT FK → orders.customer | Back-filled FK |
| `rating` | SMALLINT | 1–5 stars |
| `review_title` | VARCHAR(255) | |
| `review_body` | TEXT | Full review text |
| `is_verified_purchase` | BOOLEAN | |
| `helpful_votes` | INT | "X people found this helpful" |
| `total_votes` | INT | Total votes received |
| `is_deleted` | BOOLEAN | Soft delete for moderation |
| `review_date` | DATE | |

### 4.8 catalog.review_vote

Tracks which customers found a review helpful or not helpful.

### 4.9 catalog.product_question & catalog.product_answer

Community Q&A on product listings. Answers can come from customers, sellers, or Amazon directly (`answered_by_type`).

### 4.10 catalog.deal_event

Named sale events: Prime Day, Black Friday, Great Indian Festival, etc.

| Column | Type | Notes |
|---|---|---|
| `deal_event_id` | SERIAL PK | |
| `event_name` | VARCHAR(150) | |
| `event_type` | VARCHAR(30) | prime_day / black_friday / great_indian_festival / etc. |
| `country_id` | INT FK → core.country | Market-specific events |
| `start_date / end_date` | DATE | Event window |
| `is_active` | BOOLEAN | |

### 4.11 catalog.deal

Individual deals during sale events. Tracks claimed vs available quantity.

| Column | Type | Notes |
|---|---|---|
| `deal_id` | SERIAL PK | |
| `deal_event_id` | INT FK → catalog.deal_event | |
| `product_id` | INT FK → catalog.product | |
| `deal_type` | VARCHAR(30) | lightning / 7day / coupon / prime_exclusive / best_deal |
| `discount_pct` | NUMERIC(5,2) | Percentage discount |
| `deal_price` | NUMERIC(15,2) | Final deal price |
| `max_quantity` | INT | Inventory cap for the deal |
| `claimed_quantity` | INT | Units sold under this deal |
| `start_at / end_at` | TIMESTAMPTZ | Deal window (can be hours for lightning deals) |
| `is_active` | BOOLEAN | |

---

## 5. Schema: seller

The `seller` schema covers third-party marketplace sellers and first-party vendors.

### 5.1 seller.seller

Third-party (3P) seller accounts. These are businesses and individuals selling through the Amazon marketplace.

| Column | Type | Notes |
|---|---|---|
| `seller_id` | SERIAL PK | |
| `seller_name` | VARCHAR(200) | Legal business name |
| `seller_display_name` | VARCHAR(200) | Storefront name shown to customers |
| `email` | VARCHAR(255) UNIQUE | |
| `phone` | VARCHAR(30) | |
| `country_id` | INT FK → core.country | Seller's registered country |
| `seller_type` | VARCHAR(20) | individual / professional |
| `account_status` | VARCHAR(20) | active / suspended / deactivated / under_review |
| `registered_at` | TIMESTAMPTZ | Account creation date |
| `is_brand_registered` | BOOLEAN | Enrolled in Brand Registry |
| `is_fba_enabled` | BOOLEAN | Using Fulfillment by Amazon |
| `is_active` | BOOLEAN | |

### 5.2 seller.seller_performance

Monthly performance metrics per seller. Used for account health monitoring. Amazon uses these metrics to determine selling privileges.

| Column | Type | Notes |
|---|---|---|
| `perf_id` | SERIAL PK | |
| `seller_id` | INT FK → seller.seller | |
| `period_month` | DATE | First day of the month |
| `order_defect_rate` | NUMERIC(6,4) | ODR < 1% required |
| `late_shipment_rate` | NUMERIC(6,4) | LSR < 4% required |
| `pre_cancel_rate` | NUMERIC(6,4) | PCR < 2.5% required |
| `valid_tracking_rate` | NUMERIC(6,4) | VTR > 95% required |
| `on_time_delivery_rate` | NUMERIC(6,4) | |
| `customer_response_time_hrs` | NUMERIC(6,2) | Must be < 24 hours |
| `total_orders` | INT | Orders in period |
| `negative_feedback_count` | INT | |
| `a_to_z_claims` | INT | A-to-Z guarantee claims |
| `account_health_score` | SMALLINT | 0–1000, higher is better |

### 5.3 seller.seller_fee

Fee ledger recording charges to sellers. Amazon collects fees for referrals, FBA fulfillment, FBA storage, subscriptions, and more.

| Column | Type | Notes |
|---|---|---|
| `fee_id` | SERIAL PK | |
| `seller_id` | INT FK → seller.seller | |
| `period_month` | DATE | Month of charge |
| `fee_type` | VARCHAR(50) | referral / fba_fulfillment / fba_storage / monthly_subscription / closing / refund_admin / other |
| `order_id` | INT FK → orders.order | For per-order fees |
| `product_id` | INT FK → catalog.product | For per-product fees |
| `currency_code` | CHAR(3) | |
| `amount` | NUMERIC(15,2) | Fee amount (always positive) |

### 5.4 seller.seller_listing

Maps sellers to products with pricing and Buy Box status. A product can have many competing listings.

| Column | Type | Notes |
|---|---|---|
| `listing_id` | SERIAL PK | |
| `seller_id` | INT FK → seller.seller | |
| `product_id` | INT FK → catalog.product | |
| `sku` | VARCHAR(100) UNIQUE | Seller's internal SKU |
| `condition` | VARCHAR(20) | new / used_like_new / used_good / used_acceptable / collectible |
| `fulfillment_channel` | VARCHAR(10) | FBA (Amazon fulfills) / FBM (seller fulfills) |
| `listed_price` | NUMERIC(15,2) | Seller's asking price |
| `currency_code` | CHAR(3) | |
| `quantity_available` | INT | Stock available for sale |
| `has_buy_box` | BOOLEAN | Currently winning the Buy Box |
| `buy_box_won_at` | TIMESTAMPTZ | When this seller last won the Buy Box |
| `is_active` | BOOLEAN | |

### 5.5 seller.seller_disbursement

Fortnightly payment disbursements from Amazon to sellers.

| Column | Type | Notes |
|---|---|---|
| `disbursement_id` | SERIAL PK | |
| `seller_id` | INT FK → seller.seller | |
| `disbursement_date` | DATE | |
| `currency_code` | CHAR(3) | |
| `gross_sales` | NUMERIC(15,2) | Total sales in period |
| `total_fees` | NUMERIC(15,2) | All fees deducted |
| `refunds_issued` | NUMERIC(15,2) | Refunds processed |
| `net_disbursement` | NUMERIC(15,2) | gross_sales - total_fees - refunds_issued |
| `bank_transfer_ref` | VARCHAR(100) | Bank transaction reference |
| `status` | VARCHAR(20) | pending / completed / failed / on_hold |

### 5.6 seller.vendor

First-party (1P) vendor accounts — manufacturers and distributors who sell directly to Amazon via purchase orders.

| Column | Type | Notes |
|---|---|---|
| `vendor_id` | SERIAL PK | |
| `vendor_name` | VARCHAR(200) | |
| `vendor_code` | VARCHAR(30) UNIQUE | Amazon's internal vendor code |
| `email` | VARCHAR(255) | |
| `country_id` | INT FK → core.country | |
| `vendor_type` | VARCHAR(30) | manufacturer / distributor / wholesaler |
| `payment_terms_days` | SMALLINT | Net 15, 30, 45, or 60 |
| `is_active` | BOOLEAN | |

### 5.7 seller.vendor_purchase_order

Purchase orders issued by Amazon to vendors.

| Column | Type | Notes |
|---|---|---|
| `po_id` | SERIAL PK | |
| `vendor_id` | INT FK → seller.vendor | |
| `fc_id` | INT FK → core.fulfillment_center | Destination FC |
| `po_number` | VARCHAR(50) UNIQUE | Amazon PO number |
| `po_date` | DATE | Issue date |
| `expected_delivery_date` | DATE | |
| `currency_code` | CHAR(3) | |
| `total_amount` | NUMERIC(15,2) | Total PO value |
| `status` | VARCHAR(20) | draft / submitted / confirmed / partially_received / received / cancelled |

### 5.8 seller.vendor_po_line_item

Individual product lines within a purchase order.

| Column | Type | Notes |
|---|---|---|
| `po_line_id` | SERIAL PK | |
| `po_id` | INT FK → seller.vendor_purchase_order | |
| `product_id` | INT FK → catalog.product | |
| `quantity_ordered` | INT | |
| `quantity_received` | INT | Updated as goods arrive |
| `unit_cost` | NUMERIC(15,2) | Negotiated cost per unit |
| `currency_code` | CHAR(3) | |
| `line_total` | NUMERIC(15,2) | Computed: quantity_ordered × unit_cost |

### 5.9 seller.vendor_invoice

Invoices raised by vendors against purchase orders.

| Column | Type | Notes |
|---|---|---|
| `invoice_id` | SERIAL PK | |
| `po_id` | INT FK → seller.vendor_purchase_order | |
| `vendor_id` | INT FK → seller.vendor | |
| `invoice_number` | VARCHAR(100) | Vendor's invoice number |
| `invoice_date / due_date` | DATE | |
| `currency_code` | CHAR(3) | |
| `invoice_amount` | NUMERIC(15,2) | Total invoiced |
| `paid_amount` | NUMERIC(15,2) | Amount paid so far |
| `status` | VARCHAR(20) | pending / approved / paid / disputed / overdue |

---

## 6. Schema: orders

The `orders` schema covers the complete customer journey: account creation, placing orders, payments, returns, and customer service.

### 6.1 orders.customer

Customer accounts. Covers both US and Indian customers.

| Column | Type | Notes |
|---|---|---|
| `customer_id` | SERIAL PK | |
| `email` | VARCHAR(255) UNIQUE | Login identifier |
| `first_name / last_name` | VARCHAR(100) | |
| `phone` | VARCHAR(30) | |
| `date_of_birth` | DATE | Used for age verification (adult products) |
| `gender` | VARCHAR(10) | male / female / other / prefer_not_to_say |
| `country_id` | INT FK → core.country | Customer's home market |
| `account_status` | VARCHAR(20) | active / suspended / closed / pending_verification |
| `email_verified` | BOOLEAN | |
| `registered_at` | TIMESTAMPTZ | Account creation |
| `last_login_at` | TIMESTAMPTZ | Last session |
| `is_active` | BOOLEAN | |

### 6.2 orders.customer_address

Multiple saved addresses per customer. Each address is linked to a customer and an address type.

| Column | Type | Notes |
|---|---|---|
| `address_id` | SERIAL PK | |
| `customer_id` | INT FK → orders.customer | |
| `address_type_id` | INT FK → core.address_type | home / work / etc. |
| `full_name` | VARCHAR(200) | Recipient name |
| `phone` | VARCHAR(30) | Delivery contact |
| `address_line1 / address_line2` | VARCHAR(255) | Street address |
| `city_id` | INT FK → core.city | |
| `city_name / state_name` | VARCHAR(100) | Denormalized for display |
| `postal_code` | VARCHAR(20) | |
| `country_id` | INT FK → core.country | |
| `is_default` | BOOLEAN | Default delivery address |
| `is_active` | BOOLEAN | |

### 6.3 orders.customer_payment_method

Saved payment methods per customer. Stores masked display labels (last 4 digits, masked UPI ID) — not actual card numbers.

### 6.4 orders.prime_membership

Prime subscription records. One customer can have multiple records (e.g. lapsed and re-subscribed).

| Column | Type | Notes |
|---|---|---|
| `membership_id` | SERIAL PK | |
| `customer_id` | INT FK → orders.customer | |
| `membership_type` | VARCHAR(30) | monthly / annual / student / family / trial |
| `start_date / end_date` | DATE | Subscription window |
| `auto_renew` | BOOLEAN | |
| `currency_code` | CHAR(3) | |
| `amount_paid` | NUMERIC(15,2) | |
| `status` | VARCHAR(20) | active / expired / cancelled / paused |

### 6.5 orders.order

The central order header. Each row represents one customer transaction.

| Column | Type | Notes |
|---|---|---|
| `order_id` | SERIAL PK | |
| `order_number` | VARCHAR(30) UNIQUE | Amazon-style: 114-1234567-8901234 |
| `customer_id` | INT FK → orders.customer | |
| `shipping_address_id` | INT FK → orders.customer_address | |
| `billing_address_id` | INT FK → orders.customer_address | |
| `country_id` | INT FK → core.country | Market |
| `currency_code` | CHAR(3) | USD or INR |
| `order_status` | VARCHAR(30) | pending → confirmed → shipped → delivered → … |
| `order_channel` | VARCHAR(20) | web / mobile_app / alexa / api / store |
| `is_prime_order` | BOOLEAN | Prime fast delivery eligible |
| `is_gift` | BOOLEAN | |
| `subtotal_amount` | NUMERIC(15,2) | Pre-tax, pre-discount item total |
| `shipping_amount` | NUMERIC(15,2) | 0 for Prime orders |
| `tax_amount` | NUMERIC(15,2) | |
| `discount_amount` | NUMERIC(15,2) | Coupons, promotions |
| `total_amount` | NUMERIC(15,2) | subtotal + shipping + tax - discount |
| `ordered_at` | TIMESTAMPTZ | When order was placed |
| `promised_delivery_date` | DATE | SLA commitment to customer |
| `is_active` | BOOLEAN | |

**Order status flow:**
```
pending → confirmed → partially_shipped → shipped → delivered
                  ↘ cancelled
delivered → returned → refunded
```

### 6.6 orders.order_item

Individual line items within an order. An order can have 1–N items from different sellers.

| Column | Type | Notes |
|---|---|---|
| `order_item_id` | SERIAL PK | |
| `order_id` | INT FK → orders.order | |
| `product_id` | INT FK → catalog.product | |
| `seller_id` | INT FK → seller.seller | Who is selling this item |
| `listing_id` | INT FK → seller.seller_listing | Specific listing bought from |
| `quantity` | INT | Units ordered |
| `unit_price` | NUMERIC(15,2) | Price at time of purchase |
| `currency_code` | CHAR(3) | |
| `tax_amount / discount_amount` | NUMERIC(15,2) | Per-line amounts |
| `line_total` | NUMERIC(15,2) | (unit_price × quantity) + tax - discount |
| `fulfillment_channel` | VARCHAR(10) | FBA or FBM |
| `item_status` | VARCHAR(30) | Independent status per line item |
| `is_gift_wrapped` | BOOLEAN | |

### 6.7 orders.order_status_history

Event-sourced status change log. Every status transition for every order is recorded here with a timestamp.

This is the foundation for SCD Type 2 order dimensions in your data warehouse.

| Column | Type | Notes |
|---|---|---|
| `status_history_id` | SERIAL PK | |
| `order_id` | INT FK → orders.order | |
| `order_item_id` | INT FK → orders.order_item | NULL = order-level change |
| `status` | VARCHAR(30) | New status value |
| `notes` | TEXT | Optional agent/system notes |
| `changed_by` | VARCHAR(50) | system / agent_id / customer |
| `changed_at` | TIMESTAMPTZ | When the change occurred |

### 6.8 orders.payment

Payment transaction per order. In most cases, one payment per order.

| Column | Type | Notes |
|---|---|---|
| `payment_id` | SERIAL PK | |
| `order_id` | INT FK → orders.order | |
| `customer_id` | INT FK → orders.customer | |
| `cpm_id` | INT FK → orders.customer_payment_method | Saved payment method used |
| `payment_method_ref_id` | INT FK → core.payment_method_ref | Method type |
| `currency_code` | CHAR(3) | |
| `amount` | NUMERIC(15,2) | |
| `payment_status` | VARCHAR(20) | pending / authorized / captured / failed / refunded / partially_refunded / chargeback |
| `gateway_txn_id` | VARCHAR(100) | Payment gateway reference |
| `payment_initiated_at` | TIMESTAMPTZ | |
| `payment_completed_at` | TIMESTAMPTZ | NULL if not yet complete |

### 6.9 orders.return_request

Customer-initiated return requests.

| Column | Type | Notes |
|---|---|---|
| `return_id` | SERIAL PK | |
| `order_id` | INT FK → orders.order | |
| `customer_id` | INT FK → orders.customer | |
| `return_reason` | VARCHAR(100) | not_as_described / defective / wrong_item / changed_mind / etc. |
| `return_method` | VARCHAR(30) | drop_off / pickup / store / mail |
| `return_status` | VARCHAR(30) | requested → approved → in_transit → received → refund_initiated → closed |
| `requested_at / approved_at / received_at` | TIMESTAMPTZ | Key lifecycle timestamps |

### 6.10 orders.return_item

Items within a return request, including condition assessment and disposition.

| Column | Type | Notes |
|---|---|---|
| `return_item_id` | SERIAL PK | |
| `return_id` | INT FK → orders.return_request | |
| `order_item_id` | INT FK → orders.order_item | |
| `quantity_returned` | INT | |
| `item_condition` | VARCHAR(30) | unopened / opened / damaged / missing_parts / defective |
| `disposition` | VARCHAR(30) | resellable / refurbish / destroy / vendor_return |
| `refund_amount` | NUMERIC(15,2) | |

### 6.11 orders.refund

Refund decisions and disbursements.

| Column | Type | Notes |
|---|---|---|
| `refund_id` | SERIAL PK | |
| `return_id` | INT FK → orders.return_request | NULL for no-return refunds |
| `order_id` | INT FK → orders.order | |
| `customer_id` | INT FK → orders.customer | |
| `currency_code` | CHAR(3) | |
| `refund_amount` | NUMERIC(15,2) | |
| `refund_type` | VARCHAR(30) | original_payment / amazon_pay_balance / gift_card / bank_transfer |
| `refund_status` | VARCHAR(20) | pending / processing / completed / failed |
| `initiated_at / completed_at` | TIMESTAMPTZ | |

### 6.12 orders.customer_service_case

Customer service tickets linked to orders or accounts.

| Column | Type | Notes |
|---|---|---|
| `case_id` | SERIAL PK | |
| `customer_id` | INT FK → orders.customer | |
| `order_id` | INT FK → orders.order | NULL for account-level issues |
| `case_type` | VARCHAR(50) | delivery_issue / return_request / payment_dispute / a_to_z_claim / etc. |
| `subject` | VARCHAR(300) | Case subject line |
| `priority` | VARCHAR(10) | low / medium / high / urgent |
| `status` | VARCHAR(20) | open / in_progress / pending_customer / resolved / closed / escalated |
| `assigned_to` | VARCHAR(100) | Agent identifier |
| `opened_at / resolved_at` | TIMESTAMPTZ | |
| `sla_due_at` | TIMESTAMPTZ | SLA deadline |

### 6.13 orders.cs_case_interaction

Thread of messages, calls, and actions within a CS case.

### 6.14 orders.wishlist & orders.wishlist_item

Customer wishlists with priority and desired quantity per item.

### 6.15 orders.subscribe_save

Subscribe & Save subscriptions — recurring orders at a discounted frequency.

| Column | Type | Notes |
|---|---|---|
| `subscription_id` | SERIAL PK | |
| `customer_id` | INT FK → orders.customer | |
| `product_id` | INT FK → catalog.product | |
| `seller_id` | INT FK → seller.seller | |
| `frequency_months` | SMALLINT | Delivery frequency: 1, 2, 3, or 6 months |
| `quantity` | INT | Units per delivery |
| `discount_pct` | NUMERIC(5,2) | Typically 5–15% |
| `status` | VARCHAR(20) | active / paused / cancelled |
| `next_delivery_date` | DATE | Next scheduled order date |
| `last_order_id` | INT FK → orders.order | Most recent order placed |

---

## 7. Schema: fulfillment

The `fulfillment` schema covers the physical movement of inventory — from receiving at FCs, to storing, picking, packing, shipping, and final-mile delivery.

### 7.1 fulfillment.inventory

Current stock levels per product per fulfillment center.

| Column | Type | Notes |
|---|---|---|
| `inventory_id` | SERIAL PK | |
| `product_id` | INT FK → catalog.product | |
| `fc_id` | INT FK → core.fulfillment_center | |
| `bin_id` | INT FK → core.storage_bin | Bin location within FC |
| `quantity_on_hand` | INT | Physical units in FC |
| `quantity_reserved` | INT | Allocated to open orders |
| `quantity_inbound` | INT | Units en route from inbound shipments |
| `quantity_available` | INT GENERATED | on_hand - reserved |
| `reorder_point` | INT | Trigger threshold for replenishment |
| `reorder_quantity` | INT | How much to order when reorder point hit |
| `last_counted_at` | TIMESTAMPTZ | Last physical inventory count |
| `is_active` | BOOLEAN | |
| UNIQUE | (product_id, fc_id) | One inventory record per product per FC |

### 7.2 fulfillment.inventory_transaction

Append-only ledger of every inventory movement. Never updated — only inserted.

| Column | Type | Notes |
|---|---|---|
| `txn_id` | BIGSERIAL PK | Large sequence for high volume |
| `inventory_id` | INT FK → fulfillment.inventory | |
| `product_id` | INT FK → catalog.product | Denormalized for query performance |
| `fc_id` | INT FK → core.fulfillment_center | Denormalized |
| `txn_type` | VARCHAR(30) | receive / pick / return_stock / transfer_out / transfer_in / adjustment / damage / dispose |
| `quantity_delta` | INT | Positive = stock in, Negative = stock out |
| `reference_id` | INT | order_id or shipment_id |
| `reference_type` | VARCHAR(30) | "order" or "shipment" or "transfer" |
| `notes` | TEXT | |

### 7.3 fulfillment.inbound_shipment

Shipments arriving at FCs — either from sellers (FBA) or vendors (1P POs).

| Column | Type | Notes |
|---|---|---|
| `inbound_shipment_id` | SERIAL PK | |
| `seller_id` | INT FK → seller.seller | NULL for vendor shipments |
| `vendor_id` | INT FK → seller.vendor | NULL for seller shipments |
| `fc_id` | INT FK → core.fulfillment_center | Destination FC |
| `shipment_ref` | VARCHAR(50) UNIQUE | Amazon shipment reference |
| `shipment_type` | VARCHAR(20) | seller_fba / vendor_po / transfer |
| `carrier_id` | INT FK → core.carrier | |
| `tracking_number` | VARCHAR(100) | |
| `status` | VARCHAR(20) | planned → shipped → in_transit → receiving → received → closed |
| `shipped_at / expected_at / received_at` | TIMESTAMPTZ/DATE | Key lifecycle timestamps |
| `total_units_expected / received` | INT | Discrepancy tracking |

### 7.4 fulfillment.inbound_shipment_item

Product-level detail for each inbound shipment including damage tracking.

### 7.5 fulfillment.fc_transfer

Inter-FC inventory transfers for demand-based redistribution.

| Column | Type | Notes |
|---|---|---|
| `transfer_id` | SERIAL PK | |
| `from_fc_id` | INT FK → core.fulfillment_center | Origin FC |
| `to_fc_id` | INT FK → core.fulfillment_center | Destination FC |
| `transfer_ref` | VARCHAR(50) UNIQUE | |
| `status` | VARCHAR(20) | planned / in_transit / received / cancelled |
| `carrier_id` | INT FK → core.carrier | |
| `tracking_number` | VARCHAR(100) | |

### 7.6 fulfillment.shipment

Outbound shipments from FC to customer.

| Column | Type | Notes |
|---|---|---|
| `shipment_id` | SERIAL PK | |
| `order_id` | INT FK → orders.order | |
| `fc_id` | INT FK → core.fulfillment_center | Originating FC |
| `carrier_id` | INT FK → core.carrier | |
| `tracking_number` | VARCHAR(100) UNIQUE | Customer-facing tracking |
| `shipment_type` | VARCHAR(20) | standard / expedited / same_day / next_day / prime_now / fresh |
| `status` | VARCHAR(30) | pending → packed → picked_up → in_transit → out_for_delivery → delivered |
| `is_prime_shipment` | BOOLEAN | |
| `packed_at / shipped_at` | TIMESTAMPTZ | FC processing times |
| `estimated_delivery_date` | DATE | Promised to customer |
| `actual_delivery_date` | DATE | When actually delivered |

### 7.7 fulfillment.shipment_tracking

All carrier scan events for a shipment — the raw tracking history.

| Column | Type | Notes |
|---|---|---|
| `tracking_event_id` | BIGSERIAL PK | Large sequence for volume |
| `shipment_id` | INT FK → fulfillment.shipment | |
| `event_type` | VARCHAR(50) | "Package picked up", "Out for delivery", etc. |
| `event_description` | VARCHAR(300) | Human-readable description |
| `location_city` | VARCHAR(100) | Where the scan occurred |
| `location_country` | CHAR(2) | |
| `event_timestamp` | TIMESTAMPTZ | When the scan occurred |

### 7.8 fulfillment.delivery_attempt

Individual delivery attempts — especially useful for modelling failed deliveries.

| Column | Type | Notes |
|---|---|---|
| `attempt_id` | SERIAL PK | |
| `shipment_id` | INT FK → fulfillment.shipment | |
| `attempt_number` | SMALLINT | 1, 2, or 3 |
| `attempt_type` | VARCHAR(20) | standard / second / third / otp_required |
| `outcome` | VARCHAR(30) | delivered / not_home / address_issue / refused / rescheduled / returned |
| `attempted_at` | TIMESTAMPTZ | |
| `driver_id` | INT FK → fulfillment.delivery_partner | |

### 7.9 fulfillment.delivery_partner

DSP companies, Flex drivers, and Amazon employees doing last-mile delivery.

| Column | Type | Notes |
|---|---|---|
| `partner_id` | SERIAL PK | |
| `partner_name` | VARCHAR(200) | |
| `partner_type` | VARCHAR(20) | dsp / flex_driver / employee |
| `country_id` | INT FK → core.country | |
| `fc_id` | INT FK → core.fulfillment_center | Home station |
| `vehicle_type` | VARCHAR(30) | van / truck / bike / car / ev_van |
| `is_ev` | BOOLEAN | Electric vehicle flag |
| `is_active` | BOOLEAN | |

### 7.10 fulfillment.route & fulfillment.route_stop

Delivery routes and their individual stops. A route is a day's worth of deliveries for one driver from one station.

| Column (route) | Type | Notes |
|---|---|---|
| `route_id` | SERIAL PK | |
| `fc_id` | INT FK → core.fulfillment_center | Home station |
| `partner_id` | INT FK → fulfillment.delivery_partner | |
| `route_date` | DATE | |
| `planned_stops / completed_stops` | INT | Performance tracking |
| `status` | VARCHAR(20) | planned / in_progress / completed / incomplete |

### 7.11 fulfillment.awd_storage

Amazon Warehousing & Distribution — bulk storage for sellers before redistribution to FBA inventory.

| Column | Type | Notes |
|---|---|---|
| `awd_id` | SERIAL PK | |
| `seller_id` | INT FK → seller.seller | |
| `product_id` | INT FK → catalog.product | |
| `fc_id` | INT FK → core.fulfillment_center | |
| `pallet_count` | INT | |
| `unit_count` | INT | |
| `monthly_storage_fee` | NUMERIC(15,2) | |
| `currency_code` | CHAR(3) | |
| `received_at` | TIMESTAMPTZ | When inventory arrived |

---

## 8. Cross-Schema Relationships

The key join paths between schemas:

```
core.country
  ↓ used by all schemas

catalog.product → core.category
                → catalog.brand
                → (pricing) seller.seller

seller.seller_listing → seller.seller
                      → catalog.product

orders.order → orders.customer
             → orders.customer_address
             → core.country

orders.order_item → orders.order
                  → catalog.product
                  → seller.seller
                  → seller.seller_listing

fulfillment.shipment → orders.order
                     → core.fulfillment_center
                     → core.carrier

fulfillment.inventory → catalog.product
                      → core.fulfillment_center
```

---

## 9. CDC & Incremental Load Strategy

Every table has `updated_at TIMESTAMPTZ` auto-maintained by the `update_updated_at()` trigger. Use this for Change Data Capture (CDC) watermarks in Airflow or dbt.

### Incremental Load Pattern (dbt example)
```sql
{{ config(materialized='incremental', unique_key='order_id') }}

SELECT *
FROM {{ source('orders', 'order') }}
{% if is_incremental() %}
WHERE updated_at > (SELECT MAX(updated_at) FROM {{ this }})
{% endif %}
```

### Append-Only Tables (no CDC needed)
These tables are insert-only — use `created_at` for incrementals:
- `fulfillment.inventory_transaction`
- `orders.order_status_history`
- `fulfillment.shipment_tracking`

---

## 10. Sample Queries

### 10.1 GMV by Month and Country
```sql
SELECT
    DATE_TRUNC('month', o.ordered_at)::DATE AS month,
    c.country_code,
    COUNT(DISTINCT o.order_id)              AS orders,
    ROUND(SUM(o.total_amount)::NUMERIC, 2)  AS gmv
FROM orders.order o
JOIN core.country c ON c.country_id = o.country_id
WHERE o.order_status NOT IN ('cancelled', 'returned', 'refunded')
GROUP BY 1, 2
ORDER BY 1 DESC, 2;
```

### 10.2 Top Sellers by Net Revenue (after fees)
```sql
SELECT
    s.seller_display_name,
    SUM(d.gross_sales)       AS gross,
    SUM(d.total_fees)        AS fees,
    SUM(d.net_disbursement)  AS net_revenue
FROM seller.seller_disbursement d
JOIN seller.seller s ON s.seller_id = d.seller_id
GROUP BY s.seller_display_name
ORDER BY net_revenue DESC
LIMIT 20;
```

### 10.3 Inventory Below Reorder Point
```sql
SELECT
    p.asin,
    p.product_title,
    fc.fc_code,
    i.quantity_available,
    i.reorder_point
FROM fulfillment.inventory i
JOIN catalog.product          p  ON p.product_id = i.product_id
JOIN core.fulfillment_center  fc ON fc.fc_id      = i.fc_id
WHERE i.quantity_available <= i.reorder_point
  AND i.is_active = TRUE
ORDER BY i.quantity_available ASC;
```

### 10.4 Customer Lifetime Value
```sql
SELECT
    c.customer_id,
    c.first_name || ' ' || c.last_name AS customer_name,
    COUNT(DISTINCT o.order_id)         AS total_orders,
    SUM(o.total_amount)                AS lifetime_value,
    AVG(o.total_amount)                AS avg_order_value,
    MAX(o.ordered_at)                  AS last_order_date
FROM orders.customer c
JOIN orders.order o ON o.customer_id = c.customer_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_id, customer_name
ORDER BY lifetime_value DESC
LIMIT 50;
```

### 10.5 Delivery SLA Performance
```sql
SELECT
    s.shipment_type,
    COUNT(*)                                                      AS shipments,
    AVG(s.actual_delivery_date - s.estimated_delivery_date)       AS avg_delay_days,
    COUNT(CASE WHEN s.actual_delivery_date <= s.estimated_delivery_date THEN 1 END) AS on_time,
    ROUND(COUNT(CASE WHEN s.actual_delivery_date <= s.estimated_delivery_date THEN 1 END) * 100.0
          / NULLIF(COUNT(*), 0), 2)                               AS on_time_pct
FROM fulfillment.shipment s
WHERE s.actual_delivery_date IS NOT NULL
GROUP BY s.shipment_type
ORDER BY shipments DESC;
```

### 10.6 Return Rate by Product Category
```sql
SELECT
    cat.category_name,
    COUNT(DISTINCT oi.order_item_id)   AS items_sold,
    COUNT(DISTINCT ri.return_item_id)  AS items_returned,
    ROUND(COUNT(DISTINCT ri.return_item_id) * 100.0 /
          NULLIF(COUNT(DISTINCT oi.order_item_id), 0), 2) AS return_rate_pct
FROM orders.order_item oi
JOIN catalog.product   p   ON p.product_id   = oi.product_id
JOIN core.category     cat ON cat.category_id = p.category_id
LEFT JOIN orders.return_item ri ON ri.order_item_id = oi.order_item_id
WHERE cat.level = 1
GROUP BY cat.category_name
ORDER BY return_rate_pct DESC;
```

---

## 11. Data Warehouse Mapping

This OLTP maps naturally to a star/snowflake schema DW:

| OLTP Source | DW Target | Type |
|---|---|---|
| `orders.order` | `fact_orders` | Fact |
| `orders.order_item` | `fact_order_items` | Fact |
| `fulfillment.inventory_transaction` | `fact_inventory_movements` | Fact |
| `fulfillment.shipment_tracking` | `fact_tracking_events` | Fact |
| `orders.customer` | `dim_customer` | Dimension |
| `catalog.product` + `catalog.brand` + `core.category` | `dim_product` | Dimension |
| `seller.seller` | `dim_seller` | Dimension |
| `core.fulfillment_center` | `dim_fulfillment_center` | Dimension |
| `orders.order_status_history` | `dim_order_status` (SCD2) | Slowly Changing Dimension |
| `core.country` + `core.region` + `core.city` | `dim_geography` | Dimension |
| Date spine | `dim_date` | Date Dimension |

### Recommended dbt Layer Order
```
1. staging/   — 1:1 with OLTP tables, renamed + typed
2. intermediate/ — joins, enrichments, SCD2 logic
3. marts/dim_*  — final dimension tables
4. marts/fact_* — final fact tables
```
