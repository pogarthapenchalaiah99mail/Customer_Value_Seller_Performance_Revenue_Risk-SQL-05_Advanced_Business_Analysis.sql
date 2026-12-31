/*
PROJECT: Customer Value, Seller Performance & Revenue Risk
FILE: 05_Advanced_Business_Analysis.sql
PLATFORM: MySQL 8.0

SCOPE: Q14-Q16 — customer-segment and seller-category relationships.
Revenue is calculated at the item level using price + freight_value.
Each item's revenue is assigned only to the seller associated with that item.
An order with multiple sellers can appear in multiple seller associations
for order counts and review analysis, but item revenue is not duplicated.

CUSTOMER SEGMENTS: Reuse vw_customer_segments. Customer_ID in that view is
customers.customer_unique_id.
SELLER CATEGORIES: Classify 1,415 eligible sellers with review data and at
least 8 qualifying delivered seller-orders with both delivery dates.
- Star: sales > R$4,158.58 (upper quartile of all sellers with delivered
  orders), rounded average review >= 4.43 (upper quartile of eligible sellers),
  and rounded late-delivery rate = 0% (lower quartile of eligible sellers).
- At Risk: rounded average review <= 3.98 (lower quartile of eligible sellers)
  and rounded late rate >= 9.68% (upper quartile of eligible sellers).
- Standard: all other sellers in the eligible classified population.
The sales threshold uses the full delivered-seller population; review and
late-rate thresholds use the eligible-seller population.
*/

USE olist_customer_360;

/* Q14. Where do Champions and Big Spenders shop across seller categories?
   Business purpose: Understand seller-category associations for the two
   highest-priority customer segments. */
WITH seller_sales AS (
    SELECT
        oi.seller_id,
        SUM(oi.price + oi.freight_value) AS Total_Sales
    FROM order_items oi
    JOIN orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
seller_orders AS (
    SELECT DISTINCT seller_id, order_id
    FROM order_items
),
order_review_scores AS (
    SELECT
        order_id,
        AVG(review_score) AS Order_Review_Score
    FROM order_reviews
    GROUP BY order_id
),
seller_reviews AS (
    SELECT
        so.seller_id,
        COUNT(ors.Order_Review_Score) AS Reviewed_Order_Count,
        AVG(ors.Order_Review_Score) AS Average_Review_Score
    FROM seller_orders so
    JOIN orders o
        ON so.order_id = o.order_id
    JOIN order_review_scores ors
        ON so.order_id = ors.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY so.seller_id
),
seller_delivery AS (
    SELECT
        so.seller_id,
        COUNT(*) AS Valid_Delivery_Orders,
        SUM(
            CASE
                WHEN DATE(o.order_delivered_customer_date)
                     > DATE(o.order_estimated_delivery_date)
                THEN 1 ELSE 0
            END
        ) AS Late_Order_Count
    FROM seller_orders so
    JOIN orders o
        ON so.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
    GROUP BY so.seller_id
),
seller_metrics AS (
    SELECT
        ss.seller_id,
        ss.Total_Sales,
        sr.Reviewed_Order_Count,
        ROUND(sr.Average_Review_Score, 2) AS Average_Review_Score,
        sd.Valid_Delivery_Orders,
        sd.Late_Order_Count,
        ROUND(
            100.0 * sd.Late_Order_Count / sd.Valid_Delivery_Orders,
            2
        ) AS Late_Delivery_Rate
    FROM seller_sales ss
    JOIN seller_reviews sr
        ON ss.seller_id = sr.seller_id
    JOIN seller_delivery sd
        ON ss.seller_id = sd.seller_id
    WHERE sd.Valid_Delivery_Orders >= 8
      AND sr.Reviewed_Order_Count > 0
),
seller_categories AS (
    SELECT
        *,
        CASE
            WHEN Total_Sales > 4158.58
             AND Average_Review_Score >= 4.43
             AND Late_Delivery_Rate <= 0
                THEN 'Star'
            WHEN Average_Review_Score <= 3.98
             AND Late_Delivery_Rate >= 9.68
                THEN 'At Risk'
            ELSE 'Standard'
        END AS Seller_Category
    FROM seller_metrics
)

/* Seller metrics are aggregated independently before joining. Reviews are
   averaged per order, then associated once per distinct seller-order pair. */
SELECT
    cs.Customer_Segment,
    sc.Seller_Category,
    COUNT(DISTINCT o.order_id) AS Order_Count,
    COUNT(DISTINCT oi.seller_id) AS Seller_Count,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS Associated_Revenue
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN vw_customer_segments cs ON c.customer_unique_id = cs.Customer_ID
JOIN seller_categories sc ON oi.seller_id = sc.seller_id
WHERE o.order_status = 'delivered'
  AND cs.Customer_Segment IN ('Champions', 'Big Spenders')
GROUP BY cs.Customer_Segment, sc.Seller_Category
ORDER BY cs.Customer_Segment, Associated_Revenue DESC;

/* Q15. Compare customer count, order count and associated revenue per
   customer across customer segments and seller categories. Revenue per
   customer is a group-level ratio, not full customer lifetime value. */
WITH seller_sales AS (
    SELECT
        oi.seller_id,
        SUM(oi.price + oi.freight_value) AS Total_Sales
    FROM order_items oi
    JOIN orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
seller_orders AS (
    SELECT DISTINCT seller_id, order_id
    FROM order_items
),
order_review_scores AS (
    SELECT
        order_id,
        AVG(review_score) AS Order_Review_Score
    FROM order_reviews
    GROUP BY order_id
),
seller_reviews AS (
    SELECT
        so.seller_id,
        COUNT(ors.Order_Review_Score) AS Reviewed_Order_Count,
        AVG(ors.Order_Review_Score) AS Average_Review_Score
    FROM seller_orders so
    JOIN orders o
        ON so.order_id = o.order_id
    JOIN order_review_scores ors
        ON so.order_id = ors.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY so.seller_id
),
seller_delivery AS (
    SELECT
        so.seller_id,
        COUNT(*) AS Valid_Delivery_Orders,
        SUM(
            CASE
                WHEN DATE(o.order_delivered_customer_date)
                     > DATE(o.order_estimated_delivery_date)
                THEN 1 ELSE 0
            END
        ) AS Late_Order_Count
    FROM seller_orders so
    JOIN orders o
        ON so.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
    GROUP BY so.seller_id
),
seller_metrics AS (
    SELECT
        ss.seller_id,
        ss.Total_Sales,
        sr.Reviewed_Order_Count,
        ROUND(sr.Average_Review_Score, 2) AS Average_Review_Score,
        sd.Valid_Delivery_Orders,
        sd.Late_Order_Count,
        ROUND(
            100.0 * sd.Late_Order_Count / sd.Valid_Delivery_Orders,
            2
        ) AS Late_Delivery_Rate
    FROM seller_sales ss
    JOIN seller_reviews sr
        ON ss.seller_id = sr.seller_id
    JOIN seller_delivery sd
        ON ss.seller_id = sd.seller_id
    WHERE sd.Valid_Delivery_Orders >= 8
      AND sr.Reviewed_Order_Count > 0
),
seller_categories AS (
    SELECT
        *,
        CASE
            WHEN Total_Sales > 4158.58
             AND Average_Review_Score >= 4.43
             AND Late_Delivery_Rate <= 0
                THEN 'Star'
            WHEN Average_Review_Score <= 3.98
             AND Late_Delivery_Rate >= 9.68
                THEN 'At Risk'
            ELSE 'Standard'
        END AS Seller_Category
    FROM seller_metrics
)

/* Seller metrics are aggregated independently before joining. Reviews are
   averaged per order, then associated once per distinct seller-order pair. */
SELECT
    cs.Customer_Segment,
    sc.Seller_Category,
    COUNT(DISTINCT cs.Customer_ID) AS Customer_Count,
    COUNT(DISTINCT o.order_id) AS Order_Count,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS Associated_Revenue,
    ROUND(
        SUM(oi.price + oi.freight_value)
        / COUNT(DISTINCT cs.Customer_ID),
        2
    ) AS Revenue_Per_Customer
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN vw_customer_segments cs ON c.customer_unique_id = cs.Customer_ID
JOIN seller_categories sc ON oi.seller_id = sc.seller_id
WHERE o.order_status = 'delivered'
GROUP BY cs.Customer_Segment, sc.Seller_Category
ORDER BY cs.Customer_Segment, Associated_Revenue DESC;

/* Q16. Which customer-segment × seller-category combinations have the
   greatest associated revenue and exposure? The denominator is revenue in
   the included associations returned by this query. */
WITH seller_sales AS (
    SELECT
        oi.seller_id,
        SUM(oi.price + oi.freight_value) AS Total_Sales
    FROM order_items oi
    JOIN orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
seller_orders AS (
    SELECT DISTINCT seller_id, order_id
    FROM order_items
),
order_review_scores AS (
    SELECT
        order_id,
        AVG(review_score) AS Order_Review_Score
    FROM order_reviews
    GROUP BY order_id
),
seller_reviews AS (
    SELECT
        so.seller_id,
        COUNT(ors.Order_Review_Score) AS Reviewed_Order_Count,
        AVG(ors.Order_Review_Score) AS Average_Review_Score
    FROM seller_orders so
    JOIN orders o
        ON so.order_id = o.order_id
    JOIN order_review_scores ors
        ON so.order_id = ors.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY so.seller_id
),
seller_delivery AS (
    SELECT
        so.seller_id,
        COUNT(*) AS Valid_Delivery_Orders,
        SUM(
            CASE
                WHEN DATE(o.order_delivered_customer_date)
                     > DATE(o.order_estimated_delivery_date)
                THEN 1 ELSE 0
            END
        ) AS Late_Order_Count
    FROM seller_orders so
    JOIN orders o
        ON so.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
    GROUP BY so.seller_id
),
seller_metrics AS (
    SELECT
        ss.seller_id,
        ss.Total_Sales,
        sr.Reviewed_Order_Count,
        ROUND(sr.Average_Review_Score, 2) AS Average_Review_Score,
        sd.Valid_Delivery_Orders,
        sd.Late_Order_Count,
        ROUND(
            100.0 * sd.Late_Order_Count / sd.Valid_Delivery_Orders,
            2
        ) AS Late_Delivery_Rate
    FROM seller_sales ss
    JOIN seller_reviews sr
        ON ss.seller_id = sr.seller_id
    JOIN seller_delivery sd
        ON ss.seller_id = sd.seller_id
    WHERE sd.Valid_Delivery_Orders >= 8
      AND sr.Reviewed_Order_Count > 0
),
seller_categories AS (
    SELECT
        *,
        CASE
            WHEN Total_Sales > 4158.58
             AND Average_Review_Score >= 4.43
             AND Late_Delivery_Rate <= 0
                THEN 'Star'
            WHEN Average_Review_Score <= 3.98
             AND Late_Delivery_Rate >= 9.68
                THEN 'At Risk'
            ELSE 'Standard'
        END AS Seller_Category
    FROM seller_metrics
)

/* Seller metrics are aggregated independently before joining. Reviews are
   averaged per order, then associated once per distinct seller-order pair. */
, segment_seller_summary AS (
    SELECT
        cs.Customer_Segment,
        sc.Seller_Category,
        COUNT(DISTINCT cs.Customer_ID) AS Customer_Count,
        COUNT(DISTINCT oi.seller_id) AS Seller_Count,
        COUNT(DISTINCT o.order_id) AS Order_Count,
        SUM(oi.price + oi.freight_value) AS Associated_Revenue
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    JOIN vw_customer_segments cs ON c.customer_unique_id = cs.Customer_ID
    JOIN seller_categories sc ON oi.seller_id = sc.seller_id
    WHERE o.order_status = 'delivered'
    GROUP BY cs.Customer_Segment, sc.Seller_Category
)
SELECT
    Customer_Segment,
    Seller_Category,
    Customer_Count,
    Seller_Count,
    Order_Count,
    ROUND(Associated_Revenue, 2) AS Associated_Revenue,
    ROUND(
        100.0 * Associated_Revenue / SUM(Associated_Revenue) OVER (),
        2
    ) AS Revenue_Share_Percentage
FROM segment_seller_summary
ORDER BY Associated_Revenue DESC;

/* INTERPRETATION NOTES
- Big Spenders associated with At Risk sellers are a customer-experience
  monitoring priority; association does not establish causation.
- Standard is a residual category and can include sellers with mixed results.
- Do not present seller-associated revenue shares as unique marketplace revenue.

SQL logical order: FROM/JOIN -> WHERE -> GROUP BY -> HAVING -> SELECT ->
ORDER BY -> LIMIT.
*/
