-- PHASE 3 / TASK 4: SEVEN DIVERSE SELECT QUERIES
-- Load DUMP/ioms_database_dump.sql first. All queries are ISO SQL: no LIMIT, no DATE(), no
-- MySQL-only functions. Result sets are kept short with WHERE / HAVING filters instead.
-- USE is MySQL session setup (not an ISO statement).
USE ioms_db;

-- Query 1 (4-table JOIN + LIKE + BETWEEN + CASE):
-- Helmets (product names starting "Helmet Model 0") at Location 1 holding 20 to 40 units,
-- with a LOW/OK flag against each row's own reorder point.
SELECT
    l.LocationName,
    p.ProductID,
    p.ProductName,
    pc.CategoryName,
    pi.Quantity,
    pi.ReorderPoint,
    CASE WHEN pi.Quantity <= pi.ReorderPoint THEN 'LOW' ELSE 'OK' END AS StockStatus
FROM ProductInventory AS pi
JOIN Product AS p ON p.ProductID = pi.ProductID
JOIN ProductCategory AS pc ON pc.CategoryID = p.CategoryID
JOIN Location AS l ON l.LocationID = pi.LocationID
WHERE l.LocationID = 1
  AND p.ProductName LIKE 'Helmet Model 0%'
  AND pi.Quantity BETWEEN 20 AND 40
ORDER BY pi.Quantity, p.ProductName;

-- Query 2 (LEFT OUTER JOIN anti-join): premium products (price 240 or more) that have never
-- appeared on any order line. A product with no matching SalesOrderDetail row is still kept
-- from the left side, with NULLs on the right, so "sod.ProductID IS NULL" finds exactly those.
SELECT
    p.ProductID,
    p.ProductName,
    p.UnitPrice
FROM Product AS p
LEFT OUTER JOIN SalesOrderDetail AS sod ON sod.ProductID = p.ProductID
WHERE p.UnitPrice >= 240
  AND sod.ProductID IS NULL
ORDER BY p.UnitPrice DESC, p.ProductID;

-- Query 3 (3-table JOIN + GROUP BY + aggregates): November 2026 confirmed sales per location.
-- The TIMESTAMP literals are ISO typed literals; the range is half-open (>= start, < next start).
SELECT
    l.LocationID,
    l.LocationName,
    COUNT(DISTINCT so.OrderID) AS OrderCount,
    SUM(sod.QuantityOrdered) AS UnitsSold,
    SUM(sod.QuantityOrdered * sod.UnitPrice) AS Revenue
FROM SalesOrderHeader AS so
JOIN SalesOrderDetail AS sod ON sod.OrderID = so.OrderID
JOIN Location AS l ON l.LocationID = so.LocationID
WHERE so.OrderStatus = 'Confirmed'
  AND so.OrderDate >= TIMESTAMP '2026-11-01 00:00:00'
  AND so.OrderDate <  TIMESTAMP '2026-12-01 00:00:00'
GROUP BY l.LocationID, l.LocationName
ORDER BY Revenue DESC;

-- Query 4 (JOIN + GROUP BY + HAVING): best-selling products, i.e. products with at least
-- 140 confirmed units sold. HAVING filters groups after aggregation; WHERE cannot do that.
SELECT
    p.ProductID,
    p.ProductName,
    pc.CategoryName,
    SUM(sod.QuantityOrdered) AS UnitsSold,
    SUM(sod.QuantityOrdered * sod.UnitPrice) AS SalesRevenue
FROM Product AS p
JOIN ProductCategory AS pc ON pc.CategoryID = p.CategoryID
JOIN SalesOrderDetail AS sod ON sod.ProductID = p.ProductID
JOIN SalesOrderHeader AS so ON so.OrderID = sod.OrderID
WHERE so.OrderStatus = 'Confirmed'
GROUP BY p.ProductID, p.ProductName, pc.CategoryName
HAVING SUM(sod.QuantityOrdered) >= 140
ORDER BY UnitsSold DESC, SalesRevenue DESC;

-- Query 5 (correlated EXISTS + NOT EXISTS): customers who have at least one Pending order
-- but no Confirmed order, i.e. customers who have not yet completed a purchase.
SELECT c.CustomerID, c.CustomerName
FROM Customer AS c
WHERE EXISTS (
    SELECT 1
    FROM SalesOrderHeader AS pending_order
    WHERE pending_order.CustomerID = c.CustomerID
      AND pending_order.OrderStatus = 'Pending'
)
AND NOT EXISTS (
    SELECT 1
    FROM SalesOrderHeader AS confirmed_order
    WHERE confirmed_order.CustomerID = c.CustomerID
      AND confirmed_order.OrderStatus = 'Confirmed'
)
ORDER BY c.CustomerID;

-- Query 6 (UNION ALL inside a derived table + GROUP BY): completed outbound and inbound
-- transfer units per location. Each transfer is counted once as outbound for its source
-- and once as inbound for its destination, then the two halves are summed per location.
SELECT
    transfer_activity.LocationID,
    l.LocationName,
    SUM(transfer_activity.OutboundUnits) AS OutboundUnits,
    SUM(transfer_activity.InboundUnits) AS InboundUnits
FROM (
    SELECT SourceLocationID AS LocationID, Quantity AS OutboundUnits, 0 AS InboundUnits
    FROM InventoryTransfer
    WHERE TransferStatus = 'Completed'
    UNION ALL
    SELECT DestinationLocationID AS LocationID, 0 AS OutboundUnits, Quantity AS InboundUnits
    FROM InventoryTransfer
    WHERE TransferStatus = 'Completed'
) AS transfer_activity
JOIN Location AS l ON l.LocationID = transfer_activity.LocationID
GROUP BY transfer_activity.LocationID, l.LocationName
ORDER BY l.LocationName;

-- Query 7 (correlated scalar subqueries): products at Location 1 with 10 or fewer units left
-- whose price is more than 1.9 times the average price of their own category. The inner
-- query is re-evaluated for each product because it refers to p.CategoryID.
SELECT
    p.ProductID,
    p.ProductName,
    pc.CategoryName,
    p.UnitPrice,
    CAST((SELECT AVG(avg_p.UnitPrice)
          FROM Product AS avg_p
          WHERE avg_p.CategoryID = p.CategoryID) AS DECIMAL(10,2)) AS CategoryAvgPrice,
    pi.Quantity,
    pi.ReorderPoint
FROM Product AS p
JOIN ProductCategory AS pc ON pc.CategoryID = p.CategoryID
JOIN ProductInventory AS pi ON pi.ProductID = p.ProductID
WHERE pi.LocationID = 1
  AND pi.Quantity <= 10
  AND p.UnitPrice > 1.9 * (SELECT AVG(avg_p.UnitPrice)
                           FROM Product AS avg_p
                           WHERE avg_p.CategoryID = p.CategoryID)
ORDER BY p.UnitPrice DESC;
