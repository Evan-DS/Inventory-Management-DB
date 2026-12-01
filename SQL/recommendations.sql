-- "Frequently bought together" recommendations: association rule mining
-- (market basket analysis) over confirmed sales orders. Each confirmed order is a basket.
-- The same queries are used by the web app (APP/routes/recommendations.js).
--
--   Support(A -> B)    = orders with A and B / all orders
--   Confidence(A -> B) = orders with A and B / orders with A        (= P(B | A))
--   Lift(A -> B)       = Confidence(A -> B) / (orders with B / all orders)
--
-- Lift above 1 means B is bought with A more often than B's overall popularity explains.
-- Run in MySQL Workbench after loading DUMP/ioms_database_dump.sql.
USE ioms_db;

SET @product_id = 663;   -- Road Bike Model 0663 (change to any ProductID)
SET @min_together = 5;   -- minimum number of orders containing both products
SET @min_lift = 1;       -- only keep rules with lift above this value

-- Query 1: products most often bought together with one product (order-form suggestions).
WITH baskets AS (
    SELECT sod.OrderID, sod.ProductID
      FROM SalesOrderDetail AS sod
      JOIN SalesOrderHeader AS so ON so.OrderID = sod.OrderID
     WHERE so.OrderStatus = 'Confirmed'
),
basket_total AS (
    SELECT COUNT(DISTINCT OrderID) AS TotalOrders FROM baskets
),
product_orders AS (
    SELECT ProductID, COUNT(*) AS OrderCount FROM baskets GROUP BY ProductID
),
pairs AS (
    SELECT a.ProductID AS AntecedentID, b.ProductID AS ConsequentID, COUNT(*) AS PairCount
      FROM baskets AS a
      JOIN baskets AS b ON b.OrderID = a.OrderID AND b.ProductID <> a.ProductID
     WHERE a.ProductID = @product_id
     GROUP BY a.ProductID, b.ProductID
),
rules AS (
    SELECT pairs.AntecedentID, pairs.ConsequentID, pairs.PairCount, t.TotalOrders,
           pairs.PairCount * 1.0 / t.TotalOrders AS Support,
           pairs.PairCount * 1.0 / pa.OrderCount AS Confidence,
           (pairs.PairCount * 1.0 / pa.OrderCount) / (pb.OrderCount * 1.0 / t.TotalOrders) AS Lift
      FROM pairs
      JOIN product_orders AS pa ON pa.ProductID = pairs.AntecedentID
      JOIN product_orders AS pb ON pb.ProductID = pairs.ConsequentID
     CROSS JOIN basket_total AS t
)
SELECT p.ProductID, p.ProductName, pc.CategoryName, p.UnitPrice,
       r.PairCount AS TimesBoughtTogether, r.TotalOrders,
       ROUND(r.Support, 4) AS Support,
       ROUND(r.Confidence, 4) AS Confidence,
       ROUND(r.Lift, 2) AS Lift
  FROM rules AS r
  JOIN Product AS p ON p.ProductID = r.ConsequentID
  JOIN ProductCategory AS pc ON pc.CategoryID = p.CategoryID
 WHERE r.PairCount >= @min_together AND r.Lift > @min_lift
 ORDER BY r.Lift DESC, r.PairCount DESC, p.ProductName
 LIMIT 5;

-- Query 2: the strongest association rules across all confirmed orders.
WITH baskets AS (
    SELECT sod.OrderID, sod.ProductID
      FROM SalesOrderDetail AS sod
      JOIN SalesOrderHeader AS so ON so.OrderID = sod.OrderID
     WHERE so.OrderStatus = 'Confirmed'
),
basket_total AS (
    SELECT COUNT(DISTINCT OrderID) AS TotalOrders FROM baskets
),
product_orders AS (
    SELECT ProductID, COUNT(*) AS OrderCount FROM baskets GROUP BY ProductID
),
pairs AS (
    SELECT a.ProductID AS AntecedentID, b.ProductID AS ConsequentID, COUNT(*) AS PairCount
      FROM baskets AS a
      JOIN baskets AS b ON b.OrderID = a.OrderID AND b.ProductID <> a.ProductID
     GROUP BY a.ProductID, b.ProductID
),
rules AS (
    SELECT pairs.AntecedentID, pairs.ConsequentID, pairs.PairCount, t.TotalOrders,
           pairs.PairCount * 1.0 / t.TotalOrders AS Support,
           pairs.PairCount * 1.0 / pa.OrderCount AS Confidence,
           (pairs.PairCount * 1.0 / pa.OrderCount) / (pb.OrderCount * 1.0 / t.TotalOrders) AS Lift
      FROM pairs
      JOIN product_orders AS pa ON pa.ProductID = pairs.AntecedentID
      JOIN product_orders AS pb ON pb.ProductID = pairs.ConsequentID
     CROSS JOIN basket_total AS t
)
SELECT r.AntecedentID, pa.ProductName AS AntecedentName,
       r.ConsequentID, pb.ProductName AS ConsequentName,
       r.PairCount AS TimesBoughtTogether, r.TotalOrders,
       ROUND(r.Support, 4) AS Support,
       ROUND(r.Confidence, 4) AS Confidence,
       ROUND(r.Lift, 2) AS Lift
  FROM rules AS r
  JOIN Product AS pa ON pa.ProductID = r.AntecedentID
  JOIN Product AS pb ON pb.ProductID = r.ConsequentID
 WHERE r.PairCount >= @min_together AND r.Lift > @min_lift
 ORDER BY r.Lift DESC, r.Confidence DESC, r.PairCount DESC, pa.ProductName, pb.ProductName
 LIMIT 25;
