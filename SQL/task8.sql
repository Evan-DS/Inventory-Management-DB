-- PHASE 3 / TASK 6: TWO VIEWS, QUERIES AGAINST THEM, AND MODIFICATION TESTS
-- Run after loading the database dump. Parts 1 to 3 run cleanly as one script.
-- Part 4 contains statements that are EXPECTED to fail. Workbench stops a script at the
-- first error, so run each Part 4 statement on its own (Ctrl+Enter) to capture its error.
-- The view and query statements are ISO SQL. USE and DROP VIEW IF EXISTS are MySQL conveniences
-- (session setup and safe re-running); on a first run the two DROP VIEW lines can be skipped.
USE ioms_db;

-- PART 1: CREATE THE TWO VIEWS
DROP VIEW IF EXISTS vw_product_catalog;
DROP VIEW IF EXISTS vw_sales_order_summary;

-- View 1: one base table, direct columns only. This view is updatable.
CREATE VIEW vw_product_catalog AS
SELECT ProductID, ProductName, UnitPrice, UnitCost, Description, CategoryID
FROM Product;

-- View 2: joins, aggregation, and GROUP BY. This view is not updatable in MySQL.
CREATE VIEW vw_sales_order_summary AS
SELECT
    so.OrderID,
    so.OrderDate,
    so.OrderStatus,
    so.CustomerID,
    c.CustomerName,
    so.LocationID,
    l.LocationName,
    COUNT(sod.ProductID) AS DistinctProducts,
    SUM(sod.QuantityOrdered) AS TotalUnits,
    SUM(sod.QuantityOrdered * sod.UnitPrice) AS TotalAmount
FROM SalesOrderHeader AS so
JOIN Customer AS c ON c.CustomerID = so.CustomerID
JOIN Location AS l ON l.LocationID = so.LocationID
JOIN SalesOrderDetail AS sod ON sod.OrderID = so.OrderID
GROUP BY
    so.OrderID, so.OrderDate, so.OrderStatus,
    so.CustomerID, c.CustomerName, so.LocationID, l.LocationName;

-- PART 2: QUERY EACH VIEW (filtered so the output is short enough for the report)
SELECT *
FROM vw_product_catalog
WHERE ProductID BETWEEN 1 AND 10
ORDER BY ProductID;
SELECT *
FROM vw_sales_order_summary
WHERE OrderDate >= TIMESTAMP '2026-11-24 00:00:00'
ORDER BY OrderDate DESC;

-- PART 3: MODIFY THROUGH THE SIMPLE VIEW (both statements succeed)
-- Wrapped in a transaction and rolled back so the product data is left unchanged.
START TRANSACTION;

-- 3a) UPDATE through vw_product_catalog changes the underlying Product row.
UPDATE vw_product_catalog
SET UnitPrice = UnitPrice + 0.01
WHERE ProductID = 1;
SELECT ProductID, ProductName, UnitPrice
FROM Product
WHERE ProductID = 1;

-- 3b) INSERT through vw_product_catalog adds a Product row. This works because the view
-- exposes every NOT NULL column of Product (ProductID is AUTO_INCREMENT).
INSERT INTO vw_product_catalog (ProductName, UnitPrice, UnitCost, Description, CategoryID)
VALUES ('View Insert Test', 10.00, 5.00, 'Task 6 demonstration product inserted through the view', 1);
SELECT ProductID, ProductName, UnitPrice, CategoryID
FROM Product
WHERE ProductName = 'View Insert Test';

ROLLBACK;

-- Server's own answer to "is this view updatable?" (supports the Task 6 explanation).
SELECT TABLE_NAME, IS_UPDATABLE
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = 'ioms_db'
ORDER BY TABLE_NAME;

-- PART 4: EXPECTED FAILURES ON THE AGGREGATE VIEW
-- Each statement below is rejected because the view uses joins, aggregate functions and
-- GROUP BY, so a view row does not correspond to a single base-table row.
-- Run each one separately and capture the error message for the report.

-- 4a) Expected: ERROR 1288 - the target table of the UPDATE is not updatable.
UPDATE vw_sales_order_summary
SET TotalAmount = TotalAmount + 1
WHERE OrderID = 1;

-- 4b) Expected: ERROR 1471 - the target table of the INSERT is not insertable-into.
INSERT INTO vw_sales_order_summary (OrderID, OrderDate, OrderStatus, CustomerID, LocationID)
VALUES (999999, CURRENT_TIMESTAMP, 'Pending', 1, 1);

-- 4c) Expected: ERROR 1288 - the target table of the DELETE is not updatable.
DELETE FROM vw_sales_order_summary
WHERE OrderID = 1;
