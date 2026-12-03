USE inventory_raw;
select * from inventory_raw.products;

-- 1. Check for duplicate orders or purchase orders (0 means no duplicates)
USE inventory_raw;

SELECT 'products (should be 0)' AS table_check, COUNT(*) - COUNT(DISTINCT product_id) AS duplicate_rows FROM products
UNION ALL
SELECT 'suppliers (should be 0)', COUNT(*) - COUNT(DISTINCT supplier_id) FROM suppliers
UNION ALL
SELECT 'warehouses (should be 0)', COUNT(*) - COUNT(DISTINCT warehouse_id) FROM warehouses
UNION ALL
SELECT 'purchase_orders (should be 0)', COUNT(*) - COUNT(DISTINCT po_id) FROM purchase_orders
UNION ALL
SELECT 'cycle_counts (should be 0)', COUNT(*) - COUNT(DISTINCT count_date, warehouse_id, product_id) FROM cycle_counts
UNION ALL
SELECT 'order_lines (multi-item orders)', COUNT(*) - COUNT(DISTINCT order_id, product_id) FROM order_lines;


-- 2. Check for blanks (NULLs) or impossible numbers
SELECT 
    'products missing category' AS check_name,
    COUNT(*) AS issue_count
FROM products WHERE product_category_name IS NULL OR TRIM(product_category_name) = ''
UNION ALL
SELECT 
    'order_lines negative/zero price',
    COUNT(*)
FROM order_lines WHERE price <= 0 OR price IS NULL
UNION ALL
SELECT 
    'cycle_counts negative stock',
    COUNT(*)
FROM cycle_counts WHERE system_qty < 0 OR counted_qty < 0;

-- Standardizes data types, strips whitespaces, converts date text strings into proper MySQL `DATE` objects.
-- Removes invalid negative sales anomalies

USE inventory_staging;

-- 1. Cleaned Order Lines Staging Table
CREATE TABLE IF NOT EXISTS inventory_staging.stg_order_lines AS
SELECT 
    TRIM(order_id) AS order_id,
    CAST(order_date AS DATE) AS order_date,
    TRIM(warehouse_id) AS warehouse_id,
    TRIM(product_id) AS product_id,
    GREATEST(0, CAST(price AS DECIMAL(10, 2))) AS price
FROM inventory_raw.order_lines
WHERE order_id IS NOT NULL;



-- 2. Cleaned Stock Movements Staging Table
CREATE TABLE IF NOT EXISTS inventory_staging.stg_stock_movements AS
SELECT 
    CAST(date AS DATE) AS movement_date,
    TRIM(warehouse_id) AS warehouse_id,
    TRIM(product_id) AS product_id,
    UPPER(TRIM(type)) AS movement_type, -- OPENING, RECEIPT, ISSUE
    CAST(qty AS SIGNED) AS qty
FROM inventory_raw.stock_movements;

-- 3. Cleaned Purchase Orders Staging Table
CREATE TABLE IF NOT EXISTS inventory_staging.stg_purchase_orders AS
SELECT 
    TRIM(po_id) AS po_id,
    CAST(order_date AS DATE) AS order_date,
    TRIM(warehouse_id) AS warehouse_id,
    TRIM(product_id) AS product_id,
    TRIM(supplier_id) AS supplier_id,
    CAST(order_qty AS UNSIGNED) AS order_qty,
    CAST(promised_date AS DATE) AS promised_date,
    CAST(received_date AS DATE) AS received_date
FROM inventory_raw.purchase_orders;

select* from inventory_staging.stg_cycle_counts;

-- 4. Cleaned Cycle Counts Audit Staging Table
CREATE TABLE IF NOT EXISTS inventory_staging.stg_cycle_counts AS
SELECT 
    CAST(count_date AS DATE) AS count_date,
    TRIM(warehouse_id) AS warehouse_id,
    TRIM(product_id) AS product_id,
    CAST(system_qty AS UNSIGNED) AS system_qty,
    CAST(counted_qty AS UNSIGNED) AS counted_qty,
    (CAST(counted_qty AS SIGNED) - CAST(system_qty AS SIGNED)) AS discrepancy_qty
FROM inventory_raw.cycle_counts;


--  Build Master Lookup Lists / Dimension Tables----------

USE inventory_staging;

-- 1. Master Products Dimension Table
CREATE TABLE IF NOT EXISTS inventory_staging.dim_products AS
SELECT DISTINCT 
    TRIM(product_id) AS product_id,
    COALESCE(NULLIF(TRIM(product_category_name), ''), 'Uncategorized') AS category,
    TRIM(supplier_id) AS supplier_id,
    CAST(unit_cost AS DECIMAL(10, 2)) AS unit_cost
FROM inventory_raw.products;

USE inventory_staging;

-- 1. Add a clean English category column to dim_products
ALTER TABLE dim_products ADD COLUMN category_en VARCHAR(100);

-- 2. Translate Portuguese Olist categories into clean English
UPDATE dim_products
SET category_en = CASE category
    WHEN 'cama_mesa_banho' THEN 'Bed, Bath & Table'
    WHEN 'beleza_saude' THEN 'Health & Beauty'
    WHEN 'esporte_lazer' THEN 'Sports & Leisure'
    WHEN 'moveis_decoracao' THEN 'Furniture & Decor'
    WHEN 'informatica_acessorios' THEN 'IT & Computer Accessories'
    WHEN 'utilidades_domesticas' THEN 'Housewares'
    WHEN 'relogios_presentes' THEN 'Watches & Gifts'
    WHEN 'telefonia' THEN 'Mobile Phones & Telecom'
    WHEN 'ferramentas_jardim' THEN 'Garden & Tools'
    WHEN 'automotivo' THEN 'Automotive'
    WHEN 'brinquedos' THEN 'Toys'
    WHEN 'cool_stuff' THEN 'Cool Stuff & Gadgets'
    WHEN 'perfumaria' THEN 'Perfumery'
    WHEN 'bebes' THEN 'Baby Products'
    WHEN 'eletronicos' THEN 'Electronics'
    WHEN 'papelaria' THEN 'Stationery'
    WHEN 'fashion_bolsas_e_acessorios' THEN 'Fashion Bags & Accessories'
    WHEN 'pet_shop' THEN 'Pet Supplies'
    WHEN 'consoles_games' THEN 'Consoles & Video Games'
    WHEN 'malas_acessorios' THEN 'Luggage & Travel'
    WHEN 'eletroportateis' THEN 'Small Home Appliances'
    WHEN 'instrumentos_musicais' THEN 'Musical Instruments'
    WHEN 'casa_construcao' THEN 'Home Construction'
    WHEN 'livros_interesse_geral' THEN 'General Books'
    WHEN 'alimentos' THEN 'Food & Beverages'
    WHEN 'Uncategorized' THEN 'Uncategorized'
    ELSE CONCAT(UPPER(LEFT(REPLACE(category, '_', ' '), 1)), SUBSTRING(REPLACE(category, '_', ' '), 2))
END;


USE inventory_staging;
SET SQL_SAFE_UPDATES = 0;

UPDATE dim_products
SET category_en = 'Home Comfort & Bedding'
WHERE category LIKE 'casa%conforto%';

-- Verify all 200 products now have clean English categories
SELECT DISTINCT category, category_en FROM dim_products ORDER BY category_en;

-- 3. Check your translated categories!
SELECT category, category_en, COUNT(*) AS product_count
FROM dim_products
GROUP BY category, category_en
ORDER BY product_count DESC;


-- 2. Master Warehouses Dimension Table
CREATE TABLE IF NOT EXISTS inventory_staging.dim_warehouses AS
SELECT DISTINCT 
    TRIM(warehouse_id) AS warehouse_id,
    TRIM(name) AS warehouse_name,
    TRIM(region) AS region
FROM inventory_raw.warehouses;

-- 3. Master Suppliers Dimension Table
CREATE TABLE IF NOT EXISTS inventory_staging.dim_suppliers AS
SELECT DISTINCT 
    TRIM(supplier_id) AS supplier_id,
    TRIM(name) AS supplier_name,
    CAST(promised_lead_days AS UNSIGNED) AS promised_lead_days
FROM inventory_raw.suppliers;

-- 4. Master Calendar Dimension Table
CREATE TABLE IF NOT EXISTS inventory_staging.dim_calendar AS
WITH RECURSIVE dates AS (
    SELECT MIN(movement_date) AS calendar_date 
    FROM inventory_staging.stg_stock_movements
    UNION ALL
    SELECT calendar_date + INTERVAL 1 DAY 
    FROM dates 
    WHERE calendar_date < (SELECT MAX(movement_date) FROM inventory_staging.stg_stock_movements)
)
SELECT 
    calendar_date AS date,
    YEAR(calendar_date) AS year,
    MONTH(calendar_date) AS month_number,
    MONTHNAME(calendar_date) AS month_name,
    QUARTER(calendar_date) AS quarter,
    DAYNAME(calendar_date) AS day_name
FROM dates;

select * from inventory_staging.dim_products;


-- Calculate Daily Running Shelf Balances (inventory_analytics)

USE inventory_analytics;

-- Drop old version if re-running so table updates cleanly
DROP TABLE IF EXISTS fact_daily_inventory;

-- Build Master Daily Inventory Balance Table------
CREATE TABLE fact_daily_inventory AS
WITH daily_summaries AS (
    SELECT 
        movement_date,
        warehouse_id,
        product_id,
        SUM(CASE WHEN movement_type = 'OPENING' THEN qty ELSE 0 END) AS opening_qty,
        SUM(CASE WHEN movement_type = 'RECEIPT' THEN qty ELSE 0 END) AS receipt_qty,
        SUM(CASE WHEN movement_type = 'ISSUE'   THEN ABS(qty) ELSE 0 END) AS issue_qty,
        SUM(qty) AS net_daily_change
    FROM inventory_staging.stg_stock_movements
    GROUP BY 
        movement_date, 
        warehouse_id, 
        product_id
)
SELECT 
    movement_date  AS date,
    warehouse_id,
    product_id,
    opening_qty,
    receipt_qty,
    issue_qty,
    net_daily_change,
    SUM(net_daily_change) OVER (
        PARTITION BY warehouse_id, product_id 
        ORDER BY movement_date 
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS closing_stock_on_hand
FROM daily_summaries
ORDER BY 
    warehouse_id, 
    product_id, 
    date;

select * from inventory_analytics.fact_daily_inventory;

-- Generate Executive Business Metrics &amp; Alert Views ---

-- 1. ABC Revenue Classification (Class A = Top 80% Revenue, B = Next 15%, C = Bottom 5%)
CREATE TABLE IF NOT EXISTS inventory_analytics.fact_abc_classification AS
WITH product_revenue AS (
    SELECT 
        product_id, 
        SUM(price) AS total_revenue
    FROM inventory_staging.stg_order_lines
    GROUP BY product_id
),
ranked_revenue AS (
    SELECT 
        product_id,
        total_revenue,
        SUM(total_revenue) OVER (ORDER BY total_revenue DESC) / SUM(total_revenue) OVER () AS cumulative_ratio
    FROM product_revenue
)
SELECT 
    product_id,
    total_revenue,
    CASE 
        WHEN cumulative_ratio <= 0.80 THEN 'A'
        WHEN cumulative_ratio <= 0.95 THEN 'B'
        ELSE 'C'
    END AS abc_class
FROM ranked_revenue;

-- 2. Supplier Delivery Delay Performance (Highlighting SUP_05 Bottlenecks)
CREATE TABLE IF NOT EXISTS inventory_analytics.fact_supplier_performance AS
SELECT 
    po.po_id,
    po.supplier_id,
    s.supplier_name,
    po.product_id,
    po.order_date,
    po.promised_date,
    po.received_date,
    DATEDIFF(po.received_date, po.order_date) AS actual_lead_days,
    s.promised_lead_days,
    DATEDIFF(po.received_date, po.promised_date) AS delay_days,
    CASE 
        WHEN DATEDIFF(po.received_date, po.promised_date) > 0 THEN 1 
        ELSE 0 
    END AS is_late
FROM inventory_staging.stg_purchase_orders po
JOIN inventory_staging.dim_suppliers s 
    ON po.supplier_id = s.supplier_id;


-- 3. Live Stockout & Reorder Alert View
CREATE OR REPLACE VIEW inventory_analytics.vw_reorder_alerts AS
WITH latest_stock AS (
    SELECT 
        f.warehouse_id,
        f.product_id,
        f.closing_stock_on_hand,
        f.date,
        ROW_NUMBER() OVER (
            PARTITION BY f.warehouse_id, f.product_id 
            ORDER BY f.date DESC
        ) AS rn
    FROM inventory_analytics.fact_daily_inventory f
),
daily_sales_velocity AS (
    SELECT warehouse_id, product_id,
           SUM(issue_qty) /
           (SELECT DATEDIFF(MAX(date), MIN(date)) + 1
            FROM inventory_analytics.fact_daily_inventory) AS avg_daily_sales
    FROM inventory_analytics.fact_daily_inventory
    GROUP BY warehouse_id, product_id
)
SELECT 
    ls.warehouse_id,
    ls.product_id,
    p.category_en,
    abc.abc_class,
    ls.closing_stock_on_hand,
    v.avg_daily_sales,
    ROUND(ls.closing_stock_on_hand / NULLIF(v.avg_daily_sales, 0), 1) AS days_of_cover,
    CASE 
        WHEN ls.closing_stock_on_hand = 0 THEN 'STOCKOUT'
        WHEN ls.closing_stock_on_hand <= (v.avg_daily_sales * 14) THEN 'REORDER NOW'
        ELSE 'OK'
    END AS stock_status
FROM latest_stock ls
JOIN daily_sales_velocity v 
    ON ls.warehouse_id = v.warehouse_id 
    AND ls.product_id = v.product_id
LEFT JOIN inventory_staging.dim_products p 
    ON ls.product_id = p.product_id
LEFT JOIN inventory_analytics.fact_abc_classification abc 
    ON ls.product_id = abc.product_id
WHERE ls.rn = 1;

select * from inventory_analytics.vw_reorder_alerts

WITH latest_stock AS (
    SELECT 
        warehouse_id,
        product_id,
        closing_stock_on_hand,
        ROW_NUMBER() OVER (
            PARTITION BY warehouse_id, product_id 
            ORDER BY date DESC
        ) AS rn
    FROM inventory_analytics.fact_daily_inventory
)
SELECT 
    SUM(ls.closing_stock_on_hand) AS total_units_on_hand,
    ROUND(SUM(ls.closing_stock_on_hand * p.unit_cost), 2) AS total_stock_value
FROM latest_stock ls
JOIN inventory_staging.dim_products p 
    ON ls.product_id = p.product_id
WHERE ls.rn = 1;
