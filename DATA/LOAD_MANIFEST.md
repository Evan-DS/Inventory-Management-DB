# Data Load Manifest

Generator seed: `9014`

| Relation | Generated records |
|---|---:|
| `ProductCategory` | 20 |
| `Location` | 12 |
| `Customer` | 1,500 |
| `Product` | 3,200 |
| `ProductInventory` | 38,400 |
| `SalesOrderHeader` | 6,000 |
| `SalesOrderDetail` | 18,037 |
| `InventoryTransfer` | 750 |

The generated dataset includes thousands of records in Product, ProductInventory, SalesOrderHeader and SalesOrderDetail, and hundreds of records in InventoryTransfer. All IDs and foreign-key references are generated consistently. Completed transfers and confirmed orders are reflected in the generated ProductInventory quantities.

Sales orders follow buying patterns defined in `SRC/generate_data.py`: some anchor products are often bought together with specific companion products (e.g. a road bike with a helmet), a set of best sellers and higher-demand categories sell more often, and order volume varies by month with a summer and holiday peak.
