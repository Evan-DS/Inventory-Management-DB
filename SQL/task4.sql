-- PHASE 3 / TASK 2: THREE INSERT FORMS INTO ProductCategory
-- Run SQL/task3.sql first, on a clean database. Do not run this file over the loaded
-- dataset unless you want the four demonstration categories (IDs 90001-90004) added to it.
-- USE is MySQL session setup (not an ISO statement); everything after it is ISO SQL.
USE ioms_db;

-- 1) Single-row INSERT ... VALUES without a column list (table column order).
INSERT INTO ProductCategory
VALUES (90001, 'Demo Outdoor', 'Task 2 demonstration category: outdoor products');

-- 2) Multi-row INSERT ... VALUES with an explicit column list.
INSERT INTO ProductCategory (CategoryID, CategoryName, Description)
VALUES
    (90002, 'Demo Office', 'Task 2 demonstration category: office products'),
    (90003, 'Demo Home', 'Task 2 demonstration category: home products');

-- 3) INSERT ... SELECT: build a new category from a row already stored in ProductCategory.
-- The new key is computed from the source row (90001 + 3 = 90004), the name is a literal,
-- and the description is copied. MySQL supports this direct INSERT ... SELECT from the
-- target table; a nested subquery on the target table would be rejected.
INSERT INTO ProductCategory (CategoryID, CategoryName, Description)
SELECT
    source_category.CategoryID + 3,
    'Demo Outdoor Seasonal',
    source_category.Description
FROM ProductCategory AS source_category
WHERE source_category.CategoryID = 90001;

-- Show the resulting relation / Task 2 evidence query (SELECT *).
SELECT *
FROM ProductCategory
ORDER BY CategoryID;
