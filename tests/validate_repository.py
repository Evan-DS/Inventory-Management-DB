#!/usr/bin/env python3
"""Offline repository verification using Python's built-in SQLite engine.

This is a portability test for the schema, generated records, Phase 3 query/DML/view
logic. It does not claim to replace an actual MySQL 8 / mysql2 integration run.
"""
from __future__ import annotations

import re
import sqlite3
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DUMP = ROOT / "DUMP" / "ioms_database_dump.sql"


def mysql_to_sqlite(script: str) -> str:
    # SQLite is used only as an offline integrity/query cross-check. Remove MySQL
    # connection/session commands, AUTO_INCREMENT, table indexes, and engine suffixes.
    # Handles both the generated dump and a mysqldump export (the final dump).
    script = re.sub(r"/\*!\d*.*?\*/", "", script, flags=re.S)  # mysqldump version comments
    script = re.sub(r"(?im)^\s*(?:UN)?LOCK\s+TABLES\b[^;]*;\s*", "", script)
    script = re.sub(r"(?im)^\s*CREATE\s+DATABASE\b[^;]*;\s*", "", script)
    script = re.sub(r"(?im)^\s*USE\s+[^;]+;\s*", "", script)
    script = re.sub(r"(?im)^\s*SET\s+FOREIGN_KEY_CHECKS\s*=\s*\d+;\s*", "", script)
    # Table options such as ENGINE=InnoDB AUTO_INCREMENT=1501 DEFAULT CHARSET=... COLLATE=...
    script = re.sub(r"\)\s*ENGINE\s*=[^;]*;", ");", script, flags=re.I)
    script = re.sub(r"\bAUTO_INCREMENT\b", "", script, flags=re.I)
    script = re.sub(r"\s+COLLATE\s+\w+", "", script, flags=re.I)
    script = re.sub(r"\s+CHARACTER\s+SET\s+\w+", "", script, flags=re.I)
    script = re.sub(r"_utf8mb4(?=')", "", script)  # charset introducers: _utf8mb4'Pending'
    script = re.sub(r"\bDROP\s+TEMPORARY\s+TABLE\b", "DROP TABLE", script, flags=re.I)
    script = re.sub(r",\s*INDEX\s+\w+\s*\([^)]*\)", "", script, flags=re.I)
    script = re.sub(r",\s*KEY\s+`?\w+`?\s*\([^)]*\)", "", script, flags=re.I)  # mysqldump indexes
    script = re.sub(r"\bUNIQUE\s+KEY\s+(`?\w+`?)\s*\(", r"CONSTRAINT \1 UNIQUE (", script, flags=re.I)
    # ISO typed literals such as TIMESTAMP '2026-11-01 00:00:00' are plain strings in SQLite.
    script = re.sub(r"\b(?:TIMESTAMP|DATE)\s+(?=')", "", script, flags=re.I)
    return script


def run_script(connection: sqlite3.Connection, path: Path, mysql_mode: bool = True) -> None:
    sql = path.read_text(encoding="utf-8")
    if mysql_mode:
        sql = mysql_to_sqlite(sql)
    connection.executescript(sql)


def main() -> int:
    if not DUMP.exists():
        print(f"Missing generated dump: {DUMP}", file=sys.stderr)
        return 1

    connection = sqlite3.connect(":memory:")
    connection.row_factory = sqlite3.Row

    # mysqldump writes tables in alphabetical order, so a child table (for example
    # InventoryTransfer) loads before its parents. Load with foreign keys off, then
    # check every reference explicitly before turning enforcement on.
    dump_sql = mysql_to_sqlite(DUMP.read_text(encoding="utf-8"))
    connection.executescript(dump_sql)
    violations = connection.execute("PRAGMA foreign_key_check").fetchall()
    assert not violations, f"Dump has broken foreign-key references: {[tuple(v) for v in violations[:5]]}"
    connection.execute("PRAGMA foreign_keys = ON")
    print("PASS: database dump loads in the offline SQL adapter with no broken foreign keys")

    expected = {
        "ProductCategory": 20,
        "Location": 12,
        "Customer": 1500,
        "Product": 3200,
        "ProductInventory": 38400,
        "SalesOrderHeader": 6000,
        "InventoryTransfer": 750,
    }
    counts = {}
    for table, expected_minimum in expected.items():
        count = connection.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        counts[table] = count
        assert count == expected_minimum, f"{table}: expected {expected_minimum}, found {count}"
    detail_count = connection.execute("SELECT COUNT(*) FROM SalesOrderDetail").fetchone()[0]
    counts["SalesOrderDetail"] = detail_count
    assert detail_count >= 12000, f"Expected substantial SalesOrderDetail data, got {detail_count}"
    assert counts["Product"] >= 2000 and counts["ProductInventory"] >= 2000
    assert counts["InventoryTransfer"] >= 100
    print("PASS: dataset row-count targets", counts)

    fk_errors = connection.execute("PRAGMA foreign_key_check").fetchall()
    assert not fk_errors, f"Foreign key violations: {fk_errors[:5]}"
    negative = connection.execute(
        "SELECT COUNT(*) FROM ProductInventory WHERE Quantity < 0 OR ReorderPoint < 0"
    ).fetchone()[0]
    assert negative == 0, "Negative inventory quantity or reorder point found"
    duplicate_order_lines = connection.execute(
        "SELECT COUNT(*) FROM (SELECT OrderID, ProductID, COUNT(*) c FROM SalesOrderDetail GROUP BY OrderID, ProductID HAVING c > 1)"
    ).fetchone()[0]
    assert duplicate_order_lines == 0
    low_stock_count = connection.execute(
        "SELECT COUNT(*) FROM ProductInventory WHERE Quantity <= ReorderPoint"
    ).fetchone()[0]
    assert low_stock_count > 0, "Generated dataset should contain low-stock examples"
    print(f"PASS: primary/alternate keys, foreign keys and stock checks; {low_stock_count:,} low-stock rows")

    # The Task 1 CREATE TABLE definitions must match the canonical schema file.
    canonical_sql = (ROOT / "SQL" / "schema.sql").read_text(encoding="utf-8")
    task3_sql_source = (ROOT / "SQL" / "task3.sql").read_text(encoding="utf-8")
    table_pattern = re.compile(r"CREATE TABLE\s+(\w+)\s*\((.*?)\)\s*;", re.IGNORECASE | re.DOTALL)
    index_pattern = re.compile(r"CREATE INDEX\s+(\w+)\s+ON\s+(\w+)\s*\(([^)]*)\)\s*;", re.IGNORECASE)
    strip_comments = lambda source: re.sub(r"(?m)^\s*--.*$", "", source)
    normalize_create = lambda source: {
        name: re.sub(r"\s+", " ", body).strip()
        for name, body in table_pattern.findall(strip_comments(source))
    }
    normalize_index = lambda source: {
        name: (table, re.sub(r"\s+", "", cols))
        for name, table, cols in index_pattern.findall(strip_comments(source))
    }
    assert len(normalize_create(task3_sql_source)) == 8, "task3.sql should create exactly 8 tables"
    assert len(normalize_index(task3_sql_source)) == 9, "task3.sql should create exactly 9 indexes"
    assert "ENGINE" not in task3_sql_source.upper().replace("ENGINEERING", ""), "task3.sql should not carry MySQL table options"
    assert normalize_create(canonical_sql) == normalize_create(task3_sql_source), \
        "Task 1 CREATE TABLE definitions differ from the canonical Phase 2 schema."
    assert normalize_index(canonical_sql) == normalize_index(task3_sql_source), \
        "Task 1 CREATE INDEX definitions differ from the canonical Phase 2 schema."
    print("PASS: Task 1 CREATE TABLE / CREATE INDEX definitions match the canonical schema")

    # File layout follows the Phase 3 submission instructions: task3.sql holds only the
    # CREATE TABLE statements (Task 1) and task4.sql holds the INSERT statements (Task 2).
    assert "INSERT INTO" not in task3_sql_source.upper(), "task3.sql should contain CREATE TABLE statements only"
    task4_insert_source = (ROOT / "SQL" / "task4.sql").read_text(encoding="utf-8")
    assert len(re.findall(r"(?im)^\s*INSERT\s+INTO\b", task4_insert_source)) == 3, \
        "task4.sql should contain exactly three INSERT statements (Task 2)"

    # Tasks 1 and 2 are tested in their own empty database so CREATE TABLE is
    # actually executed (IF NOT EXISTS would otherwise skip the DDL in the
    # populated dataset connection above).
    schema_demo = sqlite3.connect(":memory:")
    schema_demo.execute("PRAGMA foreign_keys = ON")
    schema_demo.row_factory = sqlite3.Row
    run_script(schema_demo, ROOT / "SQL" / "task3.sql")
    created_tables = {row[0] for row in schema_demo.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
    ).fetchall()}
    expected_tables = {
        "ProductCategory", "Location", "Customer", "Product",
        "ProductInventory", "SalesOrderHeader", "SalesOrderDetail", "InventoryTransfer"
    }
    assert created_tables == expected_tables, f"Task 1 schema mismatch: {created_tables ^ expected_tables}"
    run_script(schema_demo, ROOT / "SQL" / "task4.sql")
    demo_count = schema_demo.execute(
        "SELECT COUNT(*) FROM ProductCategory WHERE CategoryID BETWEEN 90001 AND 90004"
    ).fetchone()[0]
    assert demo_count == 4, f"Task 2 should insert four demonstration categories, found {demo_count}"
    assert not schema_demo.execute("PRAGMA foreign_key_check").fetchall()
    schema_demo.close()
    print("PASS: task3.sql creates all eight Phase 2 tables and task4.sql demonstrates three INSERT forms")

    # ISO guard: the submitted statements must not use MySQL-only query syntax.
    for sql_name in ("task4.sql", "task6.sql", "task7.sql", "task8.sql"):
        sql_text = re.sub(r"(?m)--.*$", "", (ROOT / "SQL" / sql_name).read_text(encoding="utf-8"))
        offenders = re.findall(r"(?i)\bLIMIT\b|\bCONCAT\s*\(|\bDATE\s*\(|\bCURDATE\s*\(|\bNOW\s*\(|\bIFNULL\s*\(", sql_text)
        assert not offenders, f"{sql_name} uses non-ISO syntax: {offenders}"
    print("PASS: submitted SQL files use no LIMIT, CONCAT, DATE(), NOW(), CURDATE() or IFNULL()")

    # Task 4: all seven SELECT statements must execute successfully.
    task4 = (ROOT / "SQL" / "task6.sql").read_text(encoding="utf-8")
    task4 = re.sub(r"(?im)^\s*USE\s+[^;]+;\s*", "", task4)
    task4 = re.sub(r"(?m)^\s*--.*$", "", task4)
    task4 = mysql_to_sqlite(task4)
    select_statements = [s.strip() for s in task4.split(";") if s.strip()]
    assert len(select_statements) == 7, f"Expected 7 SELECT statements; found {len(select_statements)}"
    query_counts = []
    for index, statement in enumerate(select_statements, start=1):
        cursor = connection.execute(statement)
        rows = cursor.fetchall()
        query_counts.append(len(rows))
    print("PASS: all seven Task 4 SELECT queries execute", query_counts)

    # Offline equivalents of the new Phase 4 low-stock and best-seller API queries.
    low_stock_api_rows = connection.execute(
        """SELECT p.ProductID, p.ProductName, pc.CategoryID, pc.CategoryName,
                  l.LocationID, l.LocationName, pi.Quantity, pi.ReorderPoint,
                  (pi.ReorderPoint - pi.Quantity) AS UnitsBelowReorderPoint,
                  COALESCE(recent.RecentUnitsSold, 0) AS RecentUnitsSold
             FROM ProductInventory AS pi
             JOIN Product AS p ON p.ProductID = pi.ProductID
             JOIN ProductCategory AS pc ON pc.CategoryID = p.CategoryID
             JOIN Location AS l ON l.LocationID = pi.LocationID
             LEFT JOIN (
                 SELECT so.LocationID, sod.ProductID, SUM(sod.QuantityOrdered) AS RecentUnitsSold
                   FROM SalesOrderDetail AS sod
                   JOIN SalesOrderHeader AS so ON so.OrderID = sod.OrderID
                  WHERE so.OrderStatus = 'Confirmed' AND so.OrderDate >= '2026-10-25'
                  GROUP BY so.LocationID, sod.ProductID
             ) AS recent ON recent.ProductID = pi.ProductID AND recent.LocationID = pi.LocationID
            WHERE pi.Quantity <= pi.ReorderPoint
            ORDER BY UnitsBelowReorderPoint DESC, RecentUnitsSold DESC
            LIMIT 250"""
    ).fetchall()
    assert len(low_stock_api_rows) > 0
    assert all(row['Quantity'] <= row['ReorderPoint'] for row in low_stock_api_rows)
    analytics_api_rows = connection.execute(
        """SELECT p.ProductID, p.ProductName, pc.CategoryName,
                  SUM(sod.QuantityOrdered) AS UnitsSold,
                  ROUND(SUM(sod.QuantityOrdered * sod.UnitPrice), 2) AS SalesRevenue,
                  COALESCE(stock.CurrentInventory, 0) AS CurrentInventory
             FROM SalesOrderDetail AS sod
             JOIN SalesOrderHeader AS so ON so.OrderID = sod.OrderID
             JOIN Product AS p ON p.ProductID = sod.ProductID
             JOIN ProductCategory AS pc ON pc.CategoryID = p.CategoryID
             LEFT JOIN (
                 SELECT ProductID, SUM(Quantity) AS CurrentInventory
                   FROM ProductInventory GROUP BY ProductID
             ) AS stock ON stock.ProductID = p.ProductID
            WHERE so.OrderStatus = 'Confirmed'
              AND so.OrderDate >= '2026-01-01' AND so.OrderDate < '2026-11-25'
            GROUP BY p.ProductID, p.ProductName, pc.CategoryName, stock.CurrentInventory
            ORDER BY UnitsSold DESC, SalesRevenue DESC
            LIMIT 25"""
    ).fetchall()
    assert len(analytics_api_rows) == 25
    assert all(row['UnitsSold'] > 0 and row['CurrentInventory'] >= 0 for row in analytics_api_rows)
    print("PASS: low-stock API query includes category/location and recent sales; analytics returns best sellers and current stock")

    # Association rules ("frequently bought together"). The generator adds bundles
    # such as a road bike with a helmet, so strong rules must exist, while pairs bought
    # together by chance must stay below the default threshold of 5 orders.
    rules_sql = (ROOT / "SQL" / "recommendations.sql").read_text(encoding="utf-8")
    rules_sql = re.sub(r"(?im)^\s*USE\s+[^;]+;\s*", "", rules_sql)
    rules_sql = re.sub(r"(?m)^\s*--.*$", "", rules_sql)
    rules_sql = re.sub(r"(?is)\bSET\s+@\w+\s*=\s*[^;]+;", "", rules_sql)
    rule_statements = [s.strip() for s in rules_sql.split(";") if s.strip()]
    assert len(rule_statements) == 2, f"Expected 2 association-rule queries, found {len(rule_statements)}"
    for_product_sql, top_rules_sql = (
        re.sub(r"@(\w+)", r":\1", statement) for statement in rule_statements
    )
    top_rules = connection.execute(top_rules_sql, {"min_together": 5, "min_lift": 1}).fetchall()
    assert len(top_rules) >= 20, f"Expected many strong bundle rules, found {len(top_rules)}"
    assert all(row["TimesBoughtTogether"] >= 5 and row["Lift"] > 1 for row in top_rules)
    assert all(0 < row["Support"] <= row["Confidence"] <= 1 for row in top_rules)
    best = top_rules[0]
    pair_orders = connection.execute(
        """SELECT COUNT(*) FROM SalesOrderHeader so
            WHERE so.OrderStatus = 'Confirmed'
              AND EXISTS (SELECT 1 FROM SalesOrderDetail d WHERE d.OrderID = so.OrderID AND d.ProductID = ?)
              AND EXISTS (SELECT 1 FROM SalesOrderDetail d WHERE d.OrderID = so.OrderID AND d.ProductID = ?)""",
        (best["AntecedentID"], best["ConsequentID"]),
    ).fetchone()[0]
    assert pair_orders == best["TimesBoughtTogether"], "Pair count must match an independent EXISTS check"
    suggestions = connection.execute(
        for_product_sql, {"product_id": best["AntecedentID"], "min_together": 5, "min_lift": 1}
    ).fetchall()
    assert suggestions and suggestions[0]["ProductID"] == best["ConsequentID"]
    chance_pairs = connection.execute(
        """WITH b AS (SELECT d.OrderID, d.ProductID FROM SalesOrderDetail d
                        JOIN SalesOrderHeader so ON so.OrderID = d.OrderID
                       WHERE so.OrderStatus = 'Confirmed')
           SELECT COUNT(*) FROM (SELECT x.ProductID, y.ProductID, COUNT(*) AS c FROM b AS x
                    JOIN b AS y ON y.OrderID = x.OrderID AND x.ProductID < y.ProductID
                   GROUP BY x.ProductID, y.ProductID) WHERE c BETWEEN 4 AND 6"""
    ).fetchone()[0]
    assert chance_pairs == 0, "Chance pairs and bundle pairs should be clearly separated"
    print(f"PASS: association rules find {len(top_rules)} strong rules; top rule lift {best['Lift']}, "
          f"bought together {best['TimesBoughtTogether']} times")

    # Task 5: execute the INSERT, UPDATE and DELETE separately so each effect is asserted.
    task7 = (ROOT / "SQL" / "task7.sql").read_text(encoding="utf-8")
    task7 = re.sub(r"(?im)^\s*USE\s+[^;]+;\s*", "", task7)
    task7 = re.sub(r"(?m)^\s*--.*$", "", task7)
    # SET statements only toggle MySQL's Safe Updates session setting around the UPDATE.
    dml_statements = [s.strip() for s in task7.split(";")
                      if s.strip() and not s.strip().upper().startswith("SET ")]
    assert "SET SQL_SAFE_UPDATES = 0" in task7, "Task 5 UPDATE must disable Safe Updates (Workbench default is ON)"
    assert len(dml_statements) == 3, f"Expected 3 Task 5 DML commands, found {len(dml_statements)}"
    first_insert = dml_statements[0].upper()
    assert first_insert.startswith("INSERT INTO INVENTORYTRANSFER"), "Task 5 command 1 must insert into InventoryTransfer"
    assert "FROM PRODUCT AS P" in first_insert, "Task 5 INSERT ... SELECT must use Product as its source"
    assert "FROM INVENTORYTRANSFER" not in first_insert, "MySQL does not allow this INSERT ... SELECT to read its target table in a subquery"
    connection.execute(dml_statements[0])
    demo_transfer_count = connection.execute("SELECT COUNT(*) FROM InventoryTransfer WHERE TransferID BETWEEN 900001 AND 900003 AND TransferStatus='Pending'").fetchone()[0]
    assert demo_transfer_count == 3, f"Task 5 INSERT ... SELECT should create three demonstration transfers, found {demo_transfer_count}"
    before_update = connection.execute(
        "SELECT COUNT(*) FROM ProductInventory WHERE LocationID=1 AND ReorderPoint=25"
    ).fetchone()[0]
    connection.execute(dml_statements[1])
    updated_count = connection.execute(
        "SELECT COUNT(*) FROM ProductInventory WHERE LocationID=1 AND ReorderPoint=25"
    ).fetchone()[0]
    assert updated_count > before_update, "Task 5 UPDATE should change multiple inventory thresholds"
    connection.execute(dml_statements[2])
    assert connection.execute("SELECT COUNT(*) FROM InventoryTransfer WHERE TransferID BETWEEN 900001 AND 900003").fetchone()[0] == 0
    print(f"PASS: Task 5 INSERT created then DELETE removed three demo transfers; UPDATE changed Location 1 thresholds (now {updated_count:,} rows at 25)")

    # Task 6: both views can be created and queried. Parts 1 and 2 of task8.sql (CREATE VIEW and
    # the view queries) run offline; Parts 3 and 4 (transactions, updatability tests that must
    # raise MySQL errors) need a real MySQL server and are only checked textually.
    task8 = (ROOT / "SQL" / "task8.sql").read_text(encoding="utf-8")
    assert "-- PART 3" in task8
    view_script = mysql_to_sqlite(task8.split("-- PART 3")[0])
    connection.executescript(view_script)
    catalog_rows = connection.execute("SELECT * FROM vw_product_catalog LIMIT 5").fetchall()
    summary_rows = connection.execute("SELECT * FROM vw_sales_order_summary LIMIT 5").fetchall()
    assert len(catalog_rows) == 5 and len(summary_rows) == 5
    # Basic updatability structure checks: a direct single-table projection versus GROUP BY aggregate.
    view_sql = connection.execute(
        "SELECT name, sql FROM sqlite_master WHERE type='view' ORDER BY name"
    ).fetchall()
    view_map = {row['name']: row['sql'] for row in view_sql}
    assert 'FROM Product' in view_map['vw_product_catalog']
    assert 'GROUP BY' in view_map['vw_sales_order_summary'] and 'SUM(' in view_map['vw_sales_order_summary']
    uncommented = re.sub(r"(?m)^\s*--.*$", "", task8)
    assert 'UPDATE vw_product_catalog' in uncommented
    assert 'INSERT INTO vw_product_catalog' in uncommented
    assert 'UPDATE vw_sales_order_summary' in uncommented
    assert 'INSERT INTO vw_sales_order_summary' in uncommented
    assert 'DELETE FROM vw_sales_order_summary' in uncommented
    print("PASS: both views create/query; modification and updatability tests are present (MySQL run required)")

    # Emulate the core order/transfer transaction statements against this offline dataset.
    # This validates stock accounting and order-status transitions, not the MySQL driver.
    product_id, location_id, customer_id, order_id = 1, 1, 1, 990001
    original_stock = connection.execute(
        "SELECT Quantity FROM ProductInventory WHERE ProductID=? AND LocationID=?",
        (product_id, location_id)
    ).fetchone()[0]
    product_price = connection.execute("SELECT UnitPrice FROM Product WHERE ProductID=?", (product_id,)).fetchone()[0]
    assert original_stock >= 2
    connection.execute("BEGIN")
    connection.execute(
        "INSERT INTO SalesOrderHeader (OrderID, OrderDate, OrderStatus, CustomerID, LocationID) VALUES (?, CURRENT_TIMESTAMP, 'Pending', ?, ?)",
        (order_id, customer_id, location_id)
    )
    connection.execute(
        "INSERT INTO SalesOrderDetail (OrderID, ProductID, QuantityOrdered, UnitPrice) VALUES (?, ?, 2, ?)",
        (order_id, product_id, product_price)
    )
    connection.execute("UPDATE ProductInventory SET Quantity=Quantity-2 WHERE ProductID=? AND LocationID=? AND Quantity>=2", (product_id, location_id))
    connection.execute("UPDATE SalesOrderHeader SET OrderStatus='Confirmed' WHERE OrderID=? AND OrderStatus='Pending'", (order_id,))
    connection.commit()
    after_confirm = connection.execute("SELECT Quantity FROM ProductInventory WHERE ProductID=? AND LocationID=?", (product_id, location_id)).fetchone()[0]
    assert after_confirm == original_stock - 2
    connection.execute("BEGIN")
    connection.execute("UPDATE ProductInventory SET Quantity=Quantity+2 WHERE ProductID=? AND LocationID=?", (product_id, location_id))
    connection.execute("UPDATE SalesOrderHeader SET OrderStatus='Cancelled' WHERE OrderID=? AND OrderStatus='Confirmed'", (order_id,))
    connection.commit()
    after_cancel = connection.execute("SELECT Quantity FROM ProductInventory WHERE ProductID=? AND LocationID=?", (product_id, location_id)).fetchone()[0]
    order_status = connection.execute("SELECT OrderStatus FROM SalesOrderHeader WHERE OrderID=?", (order_id,)).fetchone()[0]
    assert after_cancel == original_stock and order_status == 'Cancelled'

    source_before = connection.execute("SELECT Quantity FROM ProductInventory WHERE ProductID=1 AND LocationID=1").fetchone()[0]
    dest_before = connection.execute("SELECT Quantity FROM ProductInventory WHERE ProductID=1 AND LocationID=2").fetchone()[0]
    connection.execute("BEGIN")
    connection.execute("UPDATE ProductInventory SET Quantity=Quantity-3 WHERE ProductID=1 AND LocationID=1 AND Quantity>=3")
    connection.execute("UPDATE ProductInventory SET Quantity=Quantity+3 WHERE ProductID=1 AND LocationID=2")
    connection.execute("INSERT INTO InventoryTransfer (TransferID, Quantity, TransferDate, TransferStatus, ProductID, SourceLocationID, DestinationLocationID) VALUES (990001, 3, CURRENT_TIMESTAMP, 'Completed', 1, 1, 2)")
    connection.commit()
    source_after = connection.execute("SELECT Quantity FROM ProductInventory WHERE ProductID=1 AND LocationID=1").fetchone()[0]
    dest_after = connection.execute("SELECT Quantity FROM ProductInventory WHERE ProductID=1 AND LocationID=2").fetchone()[0]
    assert source_after == source_before - 3 and dest_after == dest_before + 3
    print("PASS: transactional order confirmation/cancellation restores stock; transfer moves stock between locations")

    # JavaScript parser checks (no npm install/server required for syntax validation).
    node = subprocess.run(
        ["node", "--check", str(ROOT / "APP" / "server.js")],
        text=True, capture_output=True
    )
    assert node.returncode == 0, node.stderr
    node = subprocess.run(
        ["node", "--check", str(ROOT / "APP" / "public" / "app.js")],
        text=True, capture_output=True
    )
    assert node.returncode == 0, node.stderr

    # Check that every static ID selected by the browser script exists in HTML.
    html = (ROOT / "APP" / "public" / "index.html").read_text(encoding="utf-8")
    browser_js = (ROOT / "APP" / "public" / "app.js").read_text(encoding="utf-8")
    html_ids = set(re.findall(r'\bid="([A-Za-z][A-Za-z0-9_-]*)"', html))
    selected_ids = set(re.findall(r"\$\('#([A-Za-z][A-Za-z0-9_-]*)'\)", browser_js))
    missing_ids = selected_ids - html_ids
    assert not missing_ids, f"Browser JavaScript selects missing HTML IDs: {sorted(missing_ids)}"
    for feature in ["inventory", "low-stock", "orders", "transfers", "analytics"]:
        assert f'data-tab="{feature}"' in html, f"Missing Phase 4 navigation tab: {feature}"
        assert f'id="panel-{feature}"' in html, f"Missing Phase 4 panel: {feature}"
    for endpoint in ["/api/inventory", "/api/low-stock", "/api/orders", "/api/transfers", "/api/analytics/sales"]:
        assert endpoint in browser_js, f"Missing frontend workflow for {endpoint}"
    assert "confirm" in browser_js and "cancel" in browser_js
    server_js = (ROOT / "APP" / "server.js").read_text(encoding="utf-8")
    for route in ["/api/health", "/api/locations", "/api/categories", "/api/products", "/api/customers", "/api/inventory", "/api/low-stock", "/api/orders", "/api/transfers", "/api/analytics/sales"]:
        assert route in server_js, f"Missing backend route: {route}"
    assert "renderer(row, index)" in browser_js, "Analytics table must receive its row index"
    assert "beginTransaction" in server_js and "commit" in server_js and "rollback" in server_js
    print("PASS: Node.js syntax, UI selectors, five workflows, backend routes and transaction handling")

    # "Frequently bought together" recommendation files.
    for script in [ROOT / "APP" / "routes" / "recommendations.js", ROOT / "APP" / "public" / "recommendations.js"]:
        node = subprocess.run(["node", "--check", str(script)], text=True, capture_output=True)
        assert node.returncode == 0, node.stderr
    recommendations_js = (ROOT / "APP" / "public" / "recommendations.js").read_text(encoding="utf-8")
    recommendation_ids = set(re.findall(r"\$\('#([A-Za-z][A-Za-z0-9_-]*)", recommendations_js))
    missing_ids = recommendation_ids - html_ids
    assert not missing_ids, f"recommendations.js selects missing HTML IDs: {sorted(missing_ids)}"
    assert 'data-tab="recommendations"' in html and 'id="panel-recommendations"' in html
    assert html.index('src="/app.js"') < html.index('src="/recommendations.js"'), "recommendations.js must load after app.js"
    assert "app.use('/api/recommendations'" in server_js
    for endpoint in ["/api/recommendations?", "/api/recommendations/rules?"]:
        assert endpoint in recommendations_js, f"Missing frontend call to {endpoint}"
    print("PASS: recommendation scripts, Recommendations tab and API registration")

    connection.close()
    print("\nALL OFFLINE CHECKS PASSED.")
    print("Note: run the same SQL in MySQL 8 / Workbench and test the Node app against MySQL before final submission.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
