-- PHASE 3 / TASK 5: THREE INTERESTING DATA MODIFICATION COMMANDS
-- The INSERT, UPDATE and DELETE statements are ISO SQL. USE and the two SET statements around
-- the UPDATE are MySQL session settings (not ISO) and do not change any data.
USE ioms_db;

-- 1) INSERT ... SELECT: add three proposed transfers for existing products.
-- Fixed IDs make the demonstration rows easy to identify and delete below.
-- The SELECT reads from Product only; it does not read InventoryTransfer,
-- avoiding MySQL's restriction on selecting from the target table in a subquery.
INSERT INTO InventoryTransfer
    (TransferID, Quantity, TransferDate, TransferStatus, ProductID, SourceLocationID, DestinationLocationID)
SELECT
    900000 + p.ProductID,
    5,
    CURRENT_TIMESTAMP,
    'Pending',
    p.ProductID,
    1,
    2
FROM Product AS p
WHERE p.ProductID BETWEEN 1 AND 3;

-- 2) UPDATE multiple inventory records using a grouped subquery over sales details.
-- Set the reorder threshold to 25 for products with at least 5 confirmed units sold from Location 1.
-- MySQL Workbench turns "Safe Updates" on by default, and in that mode the server rejects this
-- UPDATE with ERROR 1175. Safe Updates is switched off for this one statement and the previous
-- setting is restored straight afterwards. This is a session setting, not a change to the data.
SET @previous_safe_updates = @@SQL_SAFE_UPDATES;
SET SQL_SAFE_UPDATES = 0;

-- The inner "SELECT sold.ProductID FROM (...) AS sold" wrapper is deliberate: it makes MySQL
-- build the list of qualifying products once, as a derived table. Without the wrapper the same
-- UPDATE took about 37 seconds in testing instead of 0.01 seconds (3,200 candidate rows).
UPDATE ProductInventory
SET ReorderPoint = 25,
    LastUpdated = CURRENT_TIMESTAMP
WHERE LocationID = 1
  AND ProductID IN (
      SELECT sold.ProductID
      FROM (
          SELECT sod.ProductID
          FROM SalesOrderDetail AS sod
          JOIN SalesOrderHeader AS so ON so.OrderID = sod.OrderID
          WHERE so.OrderStatus = 'Confirmed'
            AND so.LocationID = 1
          GROUP BY sod.ProductID
          HAVING SUM(sod.QuantityOrdered) >= 5
      ) AS sold
  );

SET SQL_SAFE_UPDATES = @previous_safe_updates;

-- 3) DELETE the three demonstration transfers only; do not delete operational history.
DELETE FROM InventoryTransfer
WHERE TransferID BETWEEN 900001 AND 900003
  AND TransferStatus = 'Pending'
  AND DestinationLocationID = 2;
