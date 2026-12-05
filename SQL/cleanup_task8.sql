-- Helper for re-running SQL/task8.sql: drops the two views created there.
-- Run it only if the views already exist (a DROP VIEW of a missing view is an error).
USE ioms_db;

DROP VIEW vw_product_catalog;
DROP VIEW vw_sales_order_summary;
