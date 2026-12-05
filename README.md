# Inventory-Management-DB

Database implementation for the Inventory and Order Management System (IOMS), ECE 9014.

The main focus of this repository is **Phase 3**. The `APP` folder is retained for the later Phase 4 web application.

## Repository contents

```text
SQL/       Phase 3 schema, INSERT examples, queries, modifications and views
SRC/       Python script that generates the test data and MySQL dump
DUMP/      Generated database dump
DATA/      Sample records and generated row counts
APP/       Phase 4 Express application
tests/     Offline checks for the schema, data and application code
```

## Phase 3 files

The SQL file numbers follow the Phase 3 submission instructions (`task3.sql` to `task8.sql`), which are offset from the task numbers.

| Assignment task | File |
|---|---|
| Task 1 – Create tables | `SQL/task3.sql` |
| Task 2 – Three INSERT forms | `SQL/task4.sql` |
| Task 3 – Generate and load data | `SRC/generate_data.py`, `DUMP/ioms_database_dump.sql` |
| Task 4 – Seven SELECT queries | `SQL/task6.sql` |
| Task 5 – INSERT, UPDATE and DELETE | `SQL/task7.sql` |
| Task 6 – Two views, queries and updatability tests | `SQL/task8.sql` |

`SQL/schema.sql` is the clean schema used by the data generator; `SQL/task3.sql` repeats the same CREATE TABLE and CREATE INDEX statements as the Task 1 submission file.

## Database

The database is named `ioms_db` and contains the eight relations from Phase 2:

- `ProductCategory`
- `Location`
- `Customer`
- `Product`
- `ProductInventory`
- `SalesOrderHeader`
- `SalesOrderDetail`
- `InventoryTransfer`

The schema retains the Phase 2 keys and attributes, including the composite keys in `ProductInventory` and `SalesOrderDetail`, location-specific `ReorderPoint`, and derived order totals.

## Generate or load the data

Python 3.10 or newer is required. The generator uses only the Python standard library.

The committed `DUMP/ioms_database_dump.sql` was exported from MySQL after the generated data was loaded. To load it, import it into a **clean MySQL 8.0.16+ database**. It drops and recreates the eight project tables, so do not import it into a database containing data you need to keep.

```bash
mysql -u YOUR_USER -p < DUMP/ioms_database_dump.sql
```

Then run `SQL/verify_schema.sql` to inspect the tables and row counts.

`SRC/generate_data.py` creates the data from a fixed seed. Only run it if you intend to replace the dump: by default it **overwrites** `DUMP/ioms_database_dump.sql` with its own dump format and rewrites the files in `DATA/`. Run it from the repository root:

```bash
python SRC/generate_data.py
```

The generated orders contain deliberate buying patterns (bundles such as a road bike with a helmet, best sellers, higher-demand categories and monthly seasonality) used by the Phase 4 recommendations; see the constants at the top of `SRC/generate_data.py`.

## Run the Phase 3 SQL

**Tasks 1 and 2** – on a clean server, run `SQL/setup_database.sql` (creates the empty `ioms_db` database), then `SQL/task3.sql` (creates the schema) and then `SQL/task4.sql` (three INSERT forms). Do not run either over the populated dataset unless you intend to recreate the schema.

**Tasks 3 to 6** – load the dump, then run these files in order:

1. `SQL/task6.sql` (Task 4: seven SELECT queries)
2. `SQL/task7.sql` (Task 5: INSERT, UPDATE, DELETE). It can be re-run: it deletes its own demonstration transfers (IDs 900001–900003). The UPDATE includes an always-true key predicate (`ProductID >= 1`) so that MySQL Workbench's default Safe Updates mode accepts it.
3. `SQL/task8.sql` (Task 6: views). Parts 1 to 3 run as a normal script. Part 4 holds statements that are **expected to fail** (UPDATE, INSERT and DELETE on the aggregate view); run each one separately, because Workbench stops a script at the first error. To run `task8.sql` a second time, first run `SQL/cleanup_task8.sql`, which drops the two views.

## ISO SQL notes

The Phase 3 statements are written in ISO SQL wherever MySQL allows it: plain `CREATE TABLE`, `LEFT OUTER JOIN`, `EXISTS` / `NOT EXISTS`, `UNION ALL`, `HAVING`, `CASE`, `CAST`, and typed literals such as `TIMESTAMP '2026-11-01 00:00:00'`. The queries do not use `LIMIT`; result sets are kept short with `WHERE` and `HAVING` filters instead.

These MySQL-specific items remain because MySQL has no ISO equivalent for them:

- `AUTO_INCREMENT` (MySQL does not support ISO identity columns) and the `DATETIME` type.
- `CREATE INDEX`: the ISO standard defines no index statement, but separate `CREATE INDEX` statements are the usual way to add indexes and replace MySQL's inline `INDEX` clause.
- `USE` (session setup, not part of the schema) and `CREATE DATABASE ... CHARACTER SET`, which is kept out of the Task 1 file in `SQL/setup_database.sql`.

`tests/validate_repository.py` fails if `LIMIT`, `CONCAT`, `DATE()`, `NOW()`, `CURDATE()` or `IFNULL()` appear in the submitted SQL files.

## Check the files locally

```bash
python tests/validate_repository.py
```

These are offline checks using a SQLite compatibility adapter. They are useful for catching data, relationship and query mistakes, but **they do not replace running the SQL in MySQL**. The Phase 3 report still needs screenshots of the real MySQL / Workbench responses.

## Phase 4 application

The Express application is in `APP/`. See `APP/README.md` for setup. It uses the same eight-table schema and reads database credentials from `APP/.env`. Do not commit `.env` or `node_modules`.

The "frequently bought together" recommendations use association rules (support, confidence and lift) computed in SQL; `SQL/recommendations.sql` contains the queries for MySQL Workbench and `APP/README.md` explains the method.
