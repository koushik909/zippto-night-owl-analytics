
-- Zippto Night Owl: reproducible DuckDB SQL starter
-- Timestamp rules: strings ending Z are UTC -> Asia/Kolkata; naive timestamps are already IST.
-- De-duplicate on order_id, preferring app's naive IST record when duplicate representations exist.
CREATE OR REPLACE VIEW raw_orders AS SELECT * FROM read_csv_auto('data/raw/orders.csv');
CREATE OR REPLACE VIEW normalized AS
SELECT *,
  CASE WHEN ends_with(created_at, 'Z')
       THEN timezone('Asia/Kolkata', CAST(try_cast(created_at AS TIMESTAMPTZ) AS TIMESTAMP))
       ELSE try_cast(created_at AS TIMESTAMP) END AS created_ist,
  regexp_replace(trim(city), '^(BLR|Bangalore|bengaluru)$', 'Bengaluru', 'i') AS city_stage
FROM raw_orders;
-- Use a maintained explicit city mapping in Python for the final canonical city names.
CREATE OR REPLACE VIEW deduped AS
SELECT * EXCLUDE (rn) FROM (
  SELECT *, row_number() OVER (
    PARTITION BY order_id
    ORDER BY CASE WHEN source_system='app' AND NOT ends_with(created_at,'Z') THEN 1 ELSE 0 END DESC
  ) rn
  FROM normalized
) WHERE rn=1;
-- Refund rows are negative GMV and have a -R suffix; link to delivered order IDs.
CREATE OR REPLACE VIEW delivered_clean AS
WITH base AS (
 SELECT *, CASE
   WHEN trim(city) IN ('Bengaluru','bengaluru ','bengaluru','Bangalore','BLR') THEN 'Bengaluru'
   WHEN trim(city) IN ('Mumbai','mumbai','Bombay') THEN 'Mumbai'
   WHEN trim(city) IN ('Gurugram','gurugram','Gurgaon') THEN 'Gurugram'
   WHEN trim(city) IN ('Hyderabad','hyderabad','Hyd') THEN 'Hyderabad' END city_clean
 FROM deduped
),
refunds AS (
 SELECT regexp_replace(order_id, '-R$', '') base_order_id, sum(-gmv) refund_gmv
 FROM base WHERE status='REFUNDED' AND NOT is_test GROUP BY 1
)
SELECT b.*, coalesce(r.refund_gmv,0) refund_gmv,
       hour(created_ist) order_hour,
       hour(created_ist) BETWEEN 0 AND 3 is_night,
       .22*(gmv-discount-coalesce(r.refund_gmv,0))+delivery_fee net_revenue,
       CASE WHEN hour(created_ist) BETWEEN 0 AND 3 THEN 58
            WHEN hour(created_ist) IN (4,5,22,23) THEN 42 ELSE 34 END rider_cost
FROM base b LEFT JOIN refunds r ON b.order_id=r.base_order_id
WHERE b.status='DELIVERED' AND NOT b.is_test AND b.city_clean IS NOT NULL;
-- Core answer queries (see report for final outputs and complete calculation notes)
-- Q1
SELECT count(*) delivered_orders FROM delivered_clean;
-- Q2
SELECT city_clean, sum(gmv-refund_gmv) net_gmv
FROM delivered_clean WHERE created_ist >= TIMESTAMP '2026-09-28 00:00:00'
GROUP BY 1 ORDER BY 2 DESC;
-- Q3-Q5, Q9
SELECT CASE WHEN is_night THEN 'Night' ELSE 'Day' END band,
 count(*) orders, avg(gmv) aov,
 100.0*avg(CASE WHEN delivered_minutes<=promised_minutes THEN 1 ELSE 0 END) on_time_pct,
 100.0*sum(refund_gmv)/sum(gmv) refund_rate_pct
FROM delivered_clean WHERE created_ist>=TIMESTAMP '2026-09-28 00:00:00'
GROUP BY 1;
-- Q8
WITH n AS (SELECT customer_id,count(*) n FROM delivered_clean
 WHERE created_ist>=TIMESTAMP '2026-09-28 00:00:00' AND is_night GROUP BY 1)
SELECT 100.0*avg(CASE WHEN n>=2 THEN 1 ELSE 0 END) night_repeat_pct FROM n;
-- Q10-Q11
SELECT (SELECT count(*) FROM raw_orders)-(SELECT count(DISTINCT order_id) FROM raw_orders) duplicate_rows;
SELECT count(*) utc_stamped_rows FROM raw_orders WHERE ends_with(created_at,'Z');
-- Q12
SELECT experiment_group, count(DISTINCT customer_id) assigned_users,
       count(*) FILTER (WHERE is_night) night_orders
FROM delivered_clean JOIN read_csv_auto('data/raw/experiment_assignment.csv') USING(customer_id)
WHERE created_ist>=TIMESTAMP '2026-09-28 00:00:00'
GROUP BY 1;
-- Q6/Q7 require allocating the full night-store cost to each enabled store-night,
-- including store-nights with zero orders. See Python notebook for the exact allocation.
