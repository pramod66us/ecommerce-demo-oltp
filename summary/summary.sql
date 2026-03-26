-- ============================================================
-- Amazon OLTP — Summary Report
-- Row counts, KPIs, and data quality checks
-- Each block separated by --EXEC for the Python runner
-- ============================================================

--EXEC
SELECT '============================================' AS "";
--EXEC
SELECT '  ROW COUNTS PER TABLE' AS "";
--EXEC
SELECT '============================================' AS "";

--EXEC
SELECT
    schemaname   AS schema,
    tablename    AS table_name,
    n_live_tup   AS row_count
FROM pg_stat_user_tables
WHERE schemaname IN ('core','catalog','seller','orders','fulfillment')
ORDER BY schemaname, tablename;

--EXEC
SELECT '============================================' AS "";
--EXEC
SELECT '  BUSINESS KPIs' AS "";
--EXEC
SELECT '============================================' AS "";

--EXEC
SELECT '-- Total Customers by Country' AS kpi;
--EXEC
SELECT c.country_code, COUNT(*) AS total_customers
FROM orders.customer cu
JOIN core.country c ON c.country_id = cu.country_id
GROUP BY c.country_code
ORDER BY total_customers DESC;

--EXEC
SELECT '-- Gross Merchandise Value (GMV) by Country' AS kpi;
--EXEC
SELECT
    c.country_code,
    cu.currency_code,
    ROUND(SUM(o.total_amount)::NUMERIC, 2) AS gmv,
    COUNT(DISTINCT o.order_id)             AS total_orders,
    ROUND(AVG(o.total_amount)::NUMERIC, 2) AS avg_order_value
FROM orders.order o
JOIN core.country c  ON c.country_id  = o.country_id
JOIN orders.customer cu ON cu.customer_id = o.customer_id
WHERE o.order_status NOT IN ('cancelled','returned','refunded')
GROUP BY c.country_code, cu.currency_code
ORDER BY gmv DESC;

--EXEC
SELECT '-- Orders by Status' AS kpi;
--EXEC
SELECT order_status, COUNT(*) AS order_count,
       ROUND(COUNT(*)*100.0/SUM(COUNT(*)) OVER(), 2) AS pct
FROM orders.order
GROUP BY order_status
ORDER BY order_count DESC;

--EXEC
SELECT '-- Top 10 Product Categories by Order Items' AS kpi;
--EXEC
SELECT cat.category_name, COUNT(oi.order_item_id) AS items_sold,
       ROUND(SUM(oi.line_total)::NUMERIC, 2) AS revenue
FROM orders.order_item oi
JOIN catalog.product p   ON p.product_id   = oi.product_id
JOIN core.category cat   ON cat.category_id = p.category_id
GROUP BY cat.category_name
ORDER BY items_sold DESC
LIMIT 10;

--EXEC
SELECT '-- Prime vs Non-Prime Orders' AS kpi;
--EXEC
SELECT
    is_prime_order,
    COUNT(*)                               AS order_count,
    ROUND(AVG(total_amount)::NUMERIC, 2)   AS avg_order_value,
    ROUND(SUM(total_amount)::NUMERIC, 2)   AS total_revenue
FROM orders.order
WHERE order_status = 'delivered'
GROUP BY is_prime_order;

--EXEC
SELECT '-- FBA vs FBM Revenue Split' AS kpi;
--EXEC
SELECT fulfillment_channel,
       COUNT(*)                              AS item_count,
       ROUND(SUM(line_total)::NUMERIC, 2)   AS total_revenue
FROM orders.order_item
GROUP BY fulfillment_channel;

--EXEC
SELECT '-- Top 10 Sellers by Revenue' AS kpi;
--EXEC
SELECT s.seller_name,
       COUNT(DISTINCT oi.order_id)           AS orders,
       SUM(oi.quantity)                      AS units_sold,
       ROUND(SUM(oi.line_total)::NUMERIC, 2) AS gross_revenue
FROM orders.order_item oi
JOIN seller.seller s ON s.seller_id = oi.seller_id
GROUP BY s.seller_name
ORDER BY gross_revenue DESC
LIMIT 10;

--EXEC
SELECT '-- Return Rate by Fulfillment Channel' AS kpi;
--EXEC
SELECT
    oi.fulfillment_channel,
    COUNT(DISTINCT oi.order_item_id)              AS total_items,
    COUNT(DISTINCT ri.order_item_id)              AS returned_items,
    ROUND(COUNT(DISTINCT ri.order_item_id)*100.0 /
          NULLIF(COUNT(DISTINCT oi.order_item_id),0), 2) AS return_rate_pct
FROM orders.order_item oi
LEFT JOIN orders.return_item ri ON ri.order_item_id = oi.order_item_id
GROUP BY oi.fulfillment_channel;

--EXEC
SELECT '-- Average Seller Account Health Score' AS kpi;
--EXEC
SELECT
    s.country_id,
    c.country_code,
    ROUND(AVG(sp.account_health_score)::NUMERIC, 1) AS avg_health_score,
    ROUND(AVG(sp.order_defect_rate)::NUMERIC, 4)    AS avg_odr,
    ROUND(AVG(sp.late_shipment_rate)::NUMERIC, 4)   AS avg_lsr
FROM seller.seller_performance sp
JOIN seller.seller s  ON s.seller_id  = sp.seller_id
JOIN core.country  c  ON c.country_id = s.country_id
GROUP BY s.country_id, c.country_code;

--EXEC
SELECT '-- Inventory Health by FC' AS kpi;
--EXEC
SELECT
    fc.fc_code,
    fc.fc_name,
    COUNT(DISTINCT i.product_id)          AS unique_skus,
    SUM(i.quantity_on_hand)               AS total_on_hand,
    SUM(i.quantity_reserved)              AS total_reserved,
    SUM(i.quantity_available)             AS total_available,
    SUM(CASE WHEN i.quantity_available <= i.reorder_point THEN 1 ELSE 0 END) AS skus_below_reorder
FROM fulfillment.inventory i
JOIN core.fulfillment_center fc ON fc.fc_id = i.fc_id
GROUP BY fc.fc_code, fc.fc_name
ORDER BY total_on_hand DESC;

--EXEC
SELECT '-- Delivery Performance' AS kpi;
--EXEC
SELECT
    s.shipment_type,
    COUNT(*)                                                   AS total_shipments,
    COUNT(CASE WHEN s.status='delivered' THEN 1 END)          AS delivered,
    COUNT(CASE WHEN s.status='failed' THEN 1 END)             AS failed,
    ROUND(COUNT(CASE WHEN s.status='delivered' THEN 1 END)*100.0/
          NULLIF(COUNT(*),0), 2)                               AS delivery_success_pct,
    ROUND(AVG(CASE WHEN s.actual_delivery_date IS NOT NULL
              THEN s.actual_delivery_date - s.estimated_delivery_date END)::NUMERIC, 2) AS avg_delay_days
FROM fulfillment.shipment s
GROUP BY s.shipment_type
ORDER BY total_shipments DESC;

--EXEC
SELECT '-- Average Product Rating by Top Category' AS kpi;
--EXEC
SELECT
    cat.category_name,
    COUNT(r.review_id)                       AS review_count,
    ROUND(AVG(r.rating)::NUMERIC, 2)         AS avg_rating,
    COUNT(CASE WHEN r.rating >= 4 THEN 1 END) AS positive_reviews
FROM catalog.product_review r
JOIN catalog.product p   ON p.product_id   = r.product_id
JOIN core.category   cat ON cat.category_id = p.category_id
WHERE cat.level = 1
GROUP BY cat.category_name
ORDER BY review_count DESC
LIMIT 10;

--EXEC
SELECT '-- Payment Method Distribution' AS kpi;
--EXEC
SELECT
    pm.method_name,
    COUNT(p.payment_id)                            AS payment_count,
    ROUND(SUM(p.amount)::NUMERIC, 2)               AS total_amount,
    ROUND(COUNT(*)*100.0/SUM(COUNT(*)) OVER(), 2)  AS pct_of_payments
FROM orders.payment p
JOIN core.payment_method_ref pm ON pm.payment_method_ref_id = p.payment_method_ref_id
GROUP BY pm.method_name
ORDER BY payment_count DESC;

--EXEC
SELECT '-- Monthly Order Trend (Last 12 Months)' AS kpi;
--EXEC
SELECT
    TO_CHAR(DATE_TRUNC('month', ordered_at), 'YYYY-MM') AS month,
    COUNT(*)                                             AS orders,
    ROUND(SUM(total_amount)::NUMERIC, 2)                 AS revenue
FROM orders.order
WHERE ordered_at >= NOW() - INTERVAL '12 months'
GROUP BY DATE_TRUNC('month', ordered_at)
ORDER BY month;

--EXEC
SELECT '-- Vendor Invoice Payment Status' AS kpi;
--EXEC
SELECT status,
       COUNT(*)                              AS invoices,
       ROUND(SUM(invoice_amount)::NUMERIC,2) AS total_amount,
       ROUND(SUM(paid_amount)::NUMERIC,2)    AS total_paid
FROM seller.vendor_invoice
GROUP BY status
ORDER BY total_amount DESC;

--EXEC
SELECT '============================================' AS "";
--EXEC
SELECT '  DATA QUALITY CHECKS' AS "";
--EXEC
SELECT '============================================' AS "";

--EXEC
SELECT '-- Orders with no items (should be 0)' AS check_name;
--EXEC
SELECT COUNT(*) AS orders_with_no_items
FROM orders.order o
WHERE NOT EXISTS (SELECT 1 FROM orders.order_item oi WHERE oi.order_id = o.order_id);

--EXEC
SELECT '-- Order items with no matching order' AS check_name;
--EXEC
SELECT COUNT(*) AS orphaned_order_items
FROM orders.order_item oi
WHERE NOT EXISTS (SELECT 1 FROM orders.order o WHERE o.order_id = oi.order_id);

--EXEC
SELECT '-- Products with no pricing' AS check_name;
--EXEC
SELECT COUNT(*) AS products_without_pricing
FROM catalog.product p
WHERE NOT EXISTS (SELECT 1 FROM catalog.product_pricing pp WHERE pp.product_id = p.product_id);

--EXEC
SELECT '-- Inventory records with negative available quantity' AS check_name;
--EXEC
SELECT COUNT(*) AS negative_inventory_records
FROM fulfillment.inventory
WHERE quantity_available < 0;

--EXEC
SELECT '-- Shipments without tracking events' AS check_name;
--EXEC
SELECT COUNT(*) AS shipments_without_tracking
FROM fulfillment.shipment s
WHERE s.status IN ('in_transit','out_for_delivery','delivered')
  AND NOT EXISTS (SELECT 1 FROM fulfillment.shipment_tracking st WHERE st.shipment_id = s.shipment_id);

--EXEC
SELECT '-- Duplicate ASINs check (should be 0)' AS check_name;
--EXEC
SELECT COUNT(*) AS duplicate_asins
FROM (
    SELECT asin, COUNT(*) AS cnt
    FROM catalog.product
    GROUP BY asin
    HAVING COUNT(*) > 1
) x;

--EXEC
SELECT '-- Returns without a parent order' AS check_name;
--EXEC
SELECT COUNT(*) AS orphaned_returns
FROM orders.return_request rr
WHERE NOT EXISTS (SELECT 1 FROM orders.order o WHERE o.order_id = rr.order_id);

--EXEC
SELECT '-- Refunds exceeding original order total' AS check_name;
--EXEC
SELECT COUNT(*) AS suspicious_refunds
FROM orders.refund r
JOIN orders.order  o ON o.order_id = r.order_id
WHERE r.refund_amount > o.total_amount;

--EXEC
SELECT '============================================' AS "";
--EXEC
SELECT '  FINAL DATASET SUMMARY' AS "";
--EXEC
SELECT '============================================' AS "";

--EXEC
SELECT
    (SELECT COUNT(*) FROM orders.customer)           AS total_customers,
    (SELECT COUNT(*) FROM catalog.product)           AS total_products,
    (SELECT COUNT(*) FROM seller.seller)             AS total_sellers,
    (SELECT COUNT(*) FROM orders.order)              AS total_orders,
    (SELECT COUNT(*) FROM orders.order_item)         AS total_order_items,
    (SELECT COUNT(*) FROM fulfillment.shipment)      AS total_shipments,
    (SELECT COUNT(*) FROM fulfillment.inventory)     AS total_inventory_records,
    (SELECT COUNT(*) FROM catalog.product_review)    AS total_reviews;
