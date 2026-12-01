# Sample Records for Phase 3

The following are five representative records from each relation in the generated dataset.

## ProductCategory (20 records)

| CategoryID | CategoryName | Description |
| --- | --- | --- |
| 1 | Cycling | Products classified under the cycling category. |
| 2 | Running | Products classified under the running category. |
| 3 | Camping | Products classified under the camping category. |
| 4 | Fitness | Products classified under the fitness category. |
| 5 | Safety | Products classified under the safety category. |

## Location (12 records)

| LocationID | LocationName | Street | City | PostalCode | Description |
| --- | --- | --- | --- | --- | --- |
| 1 | Windsor Main Warehouse | 1000 Walker Road | Windsor | N8Y 2N9 | Primary distribution warehouse |
| 2 | London Distribution Centre | 2500 Oxford Street E | London | N5V 4A8 | Regional distribution centre |
| 3 | Toronto North Warehouse | 80 Steeles Avenue W | Toronto | M2H 3S8 | Northern Toronto storage facility |
| 4 | Toronto West Warehouse | 1450 Kipling Avenue | Toronto | M9W 4J9 | Western Toronto storage facility |
| 5 | Ottawa Fulfillment Hub | 500 Industrial Avenue | Ottawa | K1G 0Z1 | Eastern Ontario fulfillment hub |

## Customer (1,500 records)

| CustomerID | CustomerName |
| --- | --- |
| 1 | Alex Lee 0001 |
| 2 | Jordan Scott 0002 |
| 3 | Taylor Martin 0003 |
| 4 | Morgan Young 0004 |
| 5 | Riley Wilson 0005 |

## Product (3,200 records)

| ProductID | ProductName | UnitPrice | UnitCost | Description | CategoryID |
| --- | --- | --- | --- | --- | --- |
| 1 | Camping Tent Model 0001 | 91.81 | 60.40 | Camping Tent product record 0001; category 12. | 12 |
| 2 | Safety Light Model 0002 | 189.76 | 143.76 | Safety Light product record 0002; category 3. | 3 |
| 3 | Road Bike Model 0003 | 152.62 | 111.40 | Road Bike product record 0003; category 14. | 14 |
| 4 | Sleeping Bag Model 0004 | 236.15 | 155.36 | Sleeping Bag product record 0004; category 5. | 5 |
| 5 | Hiking Pack Model 0005 | 270.61 | 162.04 | Hiking Pack product record 0005; category 16. | 16 |

## ProductInventory (38,400 records)

| ProductID | LocationID | Quantity | ReorderPoint | LastUpdated |
| --- | --- | --- | --- | --- |
| 1 | 1 | 135 | 28 | 2026-10-16 12:00:00 |
| 1 | 2 | 67 | 20 | 2026-08-24 12:00:00 |
| 1 | 3 | 108 | 44 | 2026-10-11 12:00:00 |
| 1 | 4 | 104 | 38 | 2026-08-06 12:00:00 |
| 1 | 5 | 131 | 37 | 2026-08-11 12:00:00 |

## SalesOrderHeader (6,000 records)

| OrderID | OrderDate | OrderStatus | CustomerID | LocationID |
| --- | --- | --- | --- | --- |
| 1 | 2026-07-25 10:15:00 | Confirmed | 1288 | 9 |
| 2 | 2025-03-25 15:30:00 | Confirmed | 164 | 11 |
| 3 | 2026-05-11 15:15:00 | Confirmed | 678 | 9 |
| 4 | 2025-06-30 12:15:00 | Confirmed | 655 | 1 |
| 5 | 2025-02-11 10:45:00 | Confirmed | 599 | 7 |

## SalesOrderDetail (18,037 records)

| OrderID | ProductID | QuantityOrdered | UnitPrice |
| --- | --- | --- | --- |
| 1 | 831 | 2 | 154.82 |
| 1 | 2557 | 3 | 151.72 |
| 1 | 2727 | 2 | 92.46 |
| 2 | 473 | 1 | 145.31 |
| 2 | 190 | 1 | 104.62 |

## InventoryTransfer (750 records)

| TransferID | Quantity | TransferDate | TransferStatus | ProductID | SourceLocationID | DestinationLocationID |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 2 | 2026-06-26 12:00:00 | Completed | 2916 | 1 | 9 |
| 2 | 10 | 2026-06-11 12:00:00 | Pending | 58 | 1 | 5 |
| 3 | 4 | 2026-01-31 12:00:00 | Pending | 2303 | 1 | 2 |
| 4 | 5 | 2026-07-11 12:00:00 | Completed | 2434 | 1 | 12 |
| 5 | 4 | 2026-09-24 12:00:00 | Completed | 1437 | 2 | 8 |
