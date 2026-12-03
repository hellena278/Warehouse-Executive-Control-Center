# Warehouse Inventory &amp; Stockout Analytics Engine
How does a warehouse sit on R$260K of stock yet fail to fulfill 6% of customer orders? By building an end-to-end Python ETL, MySQL Star Schema, and live telemetry control center, I uncovered $48.9K trapped in slow-moving Class C bloat while a single +8.2-day vendor bottleneck silently starved top-earning Class A shelves.
## 🎯 The problem
 
Warehouses lose money two ways at once:
 
- **Stockouts** → empty shelves, lost sales
- **Overstock** → cash trapped in stock nobody is buying
Most teams track one and miss the other. Late suppliers make both worse.

## 🔄 How the project works
 
```mermaid
flowchart LR
    A[🛒 Olist demand<br/>20K real order lines] --> B[🐍 Python / Colab<br/>simulate stock, POs,<br/>supplier delays, counts]
    B --> C[(🗄️ MySQL RAW<br/>7 tables)]
    C --> D[🧹 STAGING<br/>clean types, dates,<br/>fix anomalies]
    D --> E[⭐ ANALYTICS<br/>dim + fact star schema,<br/>ABC, reorder view]
    E --> F[📊 HTML<br/>3-page executive dashboard]
    F --> G[✅ Decisions<br/>what to order today,<br/>which supplier to fix]
```

| Stage | What it does |
|---|---|
| **1. Gather & simulate** | Real Olist orders for the top 200 SKUs; simulated stock movements, reorders, supplier delays and cycle counts |
| **2. Clean & model** | Raw → staging → star schema (`dim_*`, `fact_*`, `vw_reorder_alerts`) with duplicate/null/negative checks |
| **3. Report** | Dashboard answers four questions: *Are we healthy? What do I order today? Why do stockouts happen? Is it getting worse?* |


> **How does a warehouse sit on $260K of stock yet fail to fulfill 6% of customer orders?**  
> By building an end-to-end Python ETL, MySQL Star Schema, and live telemetry control center, I uncovered **$48.9K trapped in slow-moving Class C bloat** while a single **+8.2-day vendor bottleneck** silently starved top-earning Class A shelves.

[![Live Interactive Dashboard](dashboard_preview.png)](https://hellena278.github.io/Warehouse-Executive-Control-Center/)

### 🚀 [Click Here to Launch the Live Interactive 3-Page Dashboard →](https://hellena278.github.io/Warehouse-Executive-Control-Center/)
 
### 🧪 Prescriptive Replenishment Simulation
To validate our Reorder Point (`ROP = 3 units`) policy, the Python simulation engine models daily demand depletion and automated PO replenishment triggers across 2016–2018:

![Inventory Trajectory with Reorder Point](sawtooth_trajectory.png)

## Star Schema Pipeline

![Star schema pipeline](Star_Schema_Data_Cleaning_Pipeline.png)

### 🔍 Key Findings & Business Recommendations

* **94.0% Order Fill Rate (-1.0% Below SLA):** `578` SKU-hub pairs fell below their Reorder Point (`142` at zero stock). **Fix:** Prioritize immediate replenishment for **Class A** items in the `0–7 day` critical bucket to protect 80% of revenue first.
* **$48,920 Trapped in Class C Overstock:** Out of **$259,898** in total inventory value (`3,134` units), nearly **$49K** sits in slow-moving Class C items with `60+ days` of cover. **Fix:** Freeze reorders on `60d+` Class C items and reallocate working capital to fast-moving Class A stock.
* **Single-Vendor Bottleneck (`Lagging Corp` / `SUP_05`):** Four vendors deliver within ~0.6 days of SLA, while **Supplier 5** averages **15.2 days actual vs. 7.0 days promised (+8.2d delay)**. **Fix:** Increase safety-stock reorder triggers by 8 days specifically for `SUP_05` SKUs or renegotiate vendor penalties.
* **High Warehouse Bin Integrity (`99.3%` Accuracy):** Cycle count audits across Southeast (`99.5%`), National (`99.3%`), and South (`99.1%`) hubs show minimal physical variance (`-184` units), proving stockouts stem from **vendor lead-time delays**, not internal theft.

### ⚙️ Architecture & Stack
* **ETL & Data Engineering:** Python (`Pandas`, `SQLAlchemy`, `PyMySQL`) transforming raw Olist transactions into daily inventory snapshots (`fact_daily_inventory`) and ABC revenue tiers (`fact_abc_classification`).
* **SQL Analytics Layer:** MySQL Star Schema + `vw_reorder_alerts` view using window functions (`ROW_NUMBER()`) to prevent snapshot double-counting.
* **Frontend Control Center:** Standalone HTML5, Tailwind CSS, and SVG/Chart engine with client-side CSV parsing (`PapaParse`) for offline data loading.
