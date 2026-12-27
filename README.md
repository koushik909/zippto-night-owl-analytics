# Zippto Night Owl — Analytics submission

## Decision
Do not scale midnight–4 AM delivery in its current form. Night contribution margin is ₹-24.36/order versus ₹94.88/order by day after allocating night store costs across enabled store-nights (including zero-order nights).

## Contents
- `zippto_final_report.pdf`: CFO memo on page 1, all 12 answers, methodology and limitations.
- `dashboard.html`: interactive aggregate dashboard (city, hour band, week, experiment group).
- `zippto_analysis.ipynb`: reproducible Python analysis.
- `analysis_queries.sql`: DuckDB SQL query pack.
- `cleaned_launch_orders.csv`, `city_net_gmv.csv`, `hourly_metrics.csv`: processed analysis outputs.

## Key results
- Clean delivered orders: 316,981
- Post-launch delivered orders: 173,726; night share: 16.89%
- Night CM/order: ₹-24.36; day CM/order: ₹94.88
- Free-delivery vs control night orders per assigned user: 4.2006 vs 4.0714; lift 3.17%

## Data handling
- UTC-stamped rows converted to IST; naive timestamps treated as IST.
- Duplicate `order_id` representations collapsed, preferring the app's naive IST row.
- City aliases and whitespace normalized; test, cancelled and refund rows excluded from delivered-order count.
- Refund negative rows linked to base order using `-R` suffix.
- Night store costs allocated across all enabled store-nights in the 56-day post-launch window, even where a store had no night orders.

## Reproduction
Extract the source archive to `data/raw/`, then run `zippto_analysis.ipynb`. Install pandas, numpy, scipy, jupyter, nbformat and duckdb.
