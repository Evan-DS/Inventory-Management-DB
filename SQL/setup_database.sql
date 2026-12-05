-- Creates the empty IOMS database. Run this once, before SQL/task3.sql.
-- This is MySQL syntax with no ISO equivalent (the ISO standard does not define how a database
-- is created or what character set it uses), so it is kept out of the Task 1 file.
CREATE DATABASE IF NOT EXISTS ioms_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
