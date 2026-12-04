-- PHASE 3 / TASK 1: CREATE THE DATABASE SCHEMA
-- Run this script in a fresh MySQL 8.0.16+ database session (CHECK constraints need 8.0.16+).
-- It creates the 8 relations from the Phase 2 relational schema.
-- Task 2 (the three INSERT forms) is in task4.sql; run that file next on this clean schema.

-- Inventory and Order Management System (IOMS)
-- Relational schema from Phase 2 (8 relations), written in ISO SQL wherever MySQL allows it.
-- MySQL-specific items that remain, because MySQL has no ISO equivalent for them:
--   * CREATE DATABASE ... CHARACTER SET and USE (session setup, not part of the schema)
--   * AUTO_INCREMENT (MySQL does not support ISO identity columns)
--   * the DATETIME type (MySQL's TIMESTAMP has a different range and time-zone behaviour)
-- Indexes are created with CREATE INDEX statements after each table.

CREATE DATABASE IF NOT EXISTS ioms_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE ioms_db;

CREATE TABLE ProductCategory (
    CategoryID INT NOT NULL AUTO_INCREMENT,
    CategoryName VARCHAR(100) NOT NULL,
    Description VARCHAR(500) NOT NULL,
    CONSTRAINT pk_product_category PRIMARY KEY (CategoryID),
    CONSTRAINT uq_product_category_name UNIQUE (CategoryName)
);

CREATE TABLE Location (
    LocationID INT NOT NULL AUTO_INCREMENT,
    LocationName VARCHAR(120) NOT NULL,
    Street VARCHAR(150) NOT NULL,
    City VARCHAR(100) NOT NULL,
    PostalCode VARCHAR(16) NOT NULL,
    Description VARCHAR(500) NOT NULL,
    CONSTRAINT pk_location PRIMARY KEY (LocationID),
    CONSTRAINT uq_location_name UNIQUE (LocationName)
);

CREATE TABLE Customer (
    CustomerID INT NOT NULL AUTO_INCREMENT,
    CustomerName VARCHAR(160) NOT NULL,
    CONSTRAINT pk_customer PRIMARY KEY (CustomerID)
);

CREATE TABLE Product (
    ProductID INT NOT NULL AUTO_INCREMENT,
    ProductName VARCHAR(160) NOT NULL,
    UnitPrice DECIMAL(10,2) NOT NULL,
    UnitCost DECIMAL(10,2) NOT NULL,
    Description VARCHAR(500) NOT NULL,
    CategoryID INT NOT NULL,
    CONSTRAINT pk_product PRIMARY KEY (ProductID),
    CONSTRAINT uq_product_name UNIQUE (ProductName),
    CONSTRAINT chk_product_unit_price CHECK (UnitPrice >= 0),
    CONSTRAINT chk_product_unit_cost CHECK (UnitCost >= 0),
    CONSTRAINT fk_product_category FOREIGN KEY (CategoryID)
        REFERENCES ProductCategory (CategoryID)
        ON UPDATE CASCADE ON DELETE RESTRICT
);
CREATE INDEX idx_product_category ON Product (CategoryID);

CREATE TABLE ProductInventory (
    ProductID INT NOT NULL,
    LocationID INT NOT NULL,
    Quantity INT NOT NULL DEFAULT 0,
    ReorderPoint INT NOT NULL DEFAULT 0,
    LastUpdated DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_product_inventory PRIMARY KEY (ProductID, LocationID),
    CONSTRAINT chk_inventory_quantity CHECK (Quantity >= 0),
    CONSTRAINT chk_inventory_reorder_point CHECK (ReorderPoint >= 0),
    CONSTRAINT fk_inventory_product FOREIGN KEY (ProductID)
        REFERENCES Product (ProductID)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_inventory_location FOREIGN KEY (LocationID)
        REFERENCES Location (LocationID)
        ON UPDATE CASCADE ON DELETE RESTRICT
);
CREATE INDEX idx_inventory_location_product ON ProductInventory (LocationID, ProductID);

CREATE TABLE SalesOrderHeader (
    OrderID INT NOT NULL AUTO_INCREMENT,
    OrderDate DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    OrderStatus VARCHAR(20) NOT NULL DEFAULT 'Pending',
    CustomerID INT NOT NULL,
    LocationID INT NOT NULL,
    CONSTRAINT pk_sales_order_header PRIMARY KEY (OrderID),
    CONSTRAINT chk_sales_order_status CHECK (OrderStatus IN ('Pending', 'Confirmed', 'Cancelled')),
    CONSTRAINT fk_sales_order_customer FOREIGN KEY (CustomerID)
        REFERENCES Customer (CustomerID)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_sales_order_location FOREIGN KEY (LocationID)
        REFERENCES Location (LocationID)
        ON UPDATE CASCADE ON DELETE RESTRICT
);
CREATE INDEX idx_sales_order_date_status ON SalesOrderHeader (OrderDate, OrderStatus);
CREATE INDEX idx_sales_order_customer_date ON SalesOrderHeader (CustomerID, OrderDate);
CREATE INDEX idx_sales_order_location_date ON SalesOrderHeader (LocationID, OrderDate);

CREATE TABLE SalesOrderDetail (
    OrderID INT NOT NULL,
    ProductID INT NOT NULL,
    QuantityOrdered INT NOT NULL,
    UnitPrice DECIMAL(10,2) NOT NULL,
    CONSTRAINT pk_sales_order_detail PRIMARY KEY (OrderID, ProductID),
    CONSTRAINT chk_order_detail_quantity CHECK (QuantityOrdered > 0),
    CONSTRAINT chk_order_detail_unit_price CHECK (UnitPrice >= 0),
    CONSTRAINT fk_order_detail_header FOREIGN KEY (OrderID)
        REFERENCES SalesOrderHeader (OrderID)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_order_detail_product FOREIGN KEY (ProductID)
        REFERENCES Product (ProductID)
        ON UPDATE CASCADE ON DELETE RESTRICT
);
CREATE INDEX idx_order_detail_product ON SalesOrderDetail (ProductID, OrderID);

-- The two location foreign keys use ON UPDATE RESTRICT rather than CASCADE: MySQL does not
-- allow a column used in a CHECK constraint (chk_transfer_distinct_locations) to also be
-- changed by a foreign key referential action (ERROR 3823). LocationID is a surrogate key
-- that is never updated, so RESTRICT has no practical effect.
CREATE TABLE InventoryTransfer (
    TransferID INT NOT NULL AUTO_INCREMENT,
    Quantity INT NOT NULL,
    TransferDate DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    TransferStatus VARCHAR(20) NOT NULL DEFAULT 'Pending',
    ProductID INT NOT NULL,
    SourceLocationID INT NOT NULL,
    DestinationLocationID INT NOT NULL,
    CONSTRAINT pk_inventory_transfer PRIMARY KEY (TransferID),
    CONSTRAINT chk_transfer_quantity CHECK (Quantity > 0),
    CONSTRAINT chk_transfer_status CHECK (TransferStatus IN ('Pending', 'Completed', 'Cancelled')),
    CONSTRAINT chk_transfer_distinct_locations CHECK (SourceLocationID <> DestinationLocationID),
    CONSTRAINT fk_transfer_product FOREIGN KEY (ProductID)
        REFERENCES Product (ProductID)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_transfer_source_location FOREIGN KEY (SourceLocationID)
        REFERENCES Location (LocationID)
        ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_transfer_destination_location FOREIGN KEY (DestinationLocationID)
        REFERENCES Location (LocationID)
        ON UPDATE RESTRICT ON DELETE RESTRICT
);
CREATE INDEX idx_transfer_product_date ON InventoryTransfer (ProductID, TransferDate);
CREATE INDEX idx_transfer_source_date ON InventoryTransfer (SourceLocationID, TransferDate);
CREATE INDEX idx_transfer_destination_date ON InventoryTransfer (DestinationLocationID, TransferDate);

-- Evidence for Task 1: run SQL/verify_schema.sql for DESCRIBE output of every table.
-- For the bulk data of Task 3, load DUMP/ioms_database_dump.sql into a clean ioms_db.
