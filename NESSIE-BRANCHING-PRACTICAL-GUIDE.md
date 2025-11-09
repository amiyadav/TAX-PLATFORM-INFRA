# Hands-On: Nessie Branching & Time-Travel with Trino

This guide walks you through practical examples of:
1. **Querying different branches** in Trino
2. **Creating tags** for historical snapshots
3. **Making changes** and comparing states
4. **Time-travel queries** to see data as it was

---

## Part 1: Setup - Create Baseline Data

### Step 1: Create Schema and Table (on main branch)

```bash
# Create schema
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
CREATE SCHEMA IF NOT EXISTS nessie.tax_data"

# Create table
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
CREATE TABLE IF NOT EXISTS nessie.tax_data.employees (
    emp_id INTEGER,
    name VARCHAR,
    department VARCHAR,
    salary DECIMAL(10,2),
    hire_date DATE
) WITH (
    format = 'PARQUET'
)"

# Insert initial data
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
INSERT INTO nessie.tax_data.employees VALUES
(1, 'Alice Johnson', 'Engineering', 95000.00, DATE '2020-01-15'),
(2, 'Bob Smith', 'Sales', 75000.00, DATE '2021-03-20'),
(3, 'Carol Davis', 'Engineering', 105000.00, DATE '2019-11-01')"

# Verify data
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
SELECT * FROM nessie.tax_data.employees ORDER BY emp_id"
```

**Expected Output:**
```
1 | Alice Johnson | Engineering | 95000.00  | 2020-01-15
2 | Bob Smith     | Sales       | 75000.00  | 2021-03-20
3 | Carol Davis   | Engineering | 105000.00 | 2019-11-01
```

---

## Part 2: Time-Travel - Tag, Change, Compare

### Step 2: Create a Historical Tag (Snapshot)

```bash
# Get current main branch hash
MAIN_HASH=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="main") | .hash')
echo "Main branch hash: $MAIN_HASH"

# Create tag "before-salary-updates"
curl -X POST "http://localhost:30192/api/v2/trees?name=before-salary-updates&type=TAG" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"BRANCH\",\"name\":\"main\",\"hash\":\"$MAIN_HASH\"}"

# Verify tag was created
curl -s http://localhost:30192/api/v2/trees | jq '.references[] | select(.type=="TAG")'
```

**Expected Output:**
```json
{
  "type": "TAG",
  "name": "before-salary-updates",
  "hash": "xxx...xxx"
}
```

### Step 3: Make Changes to Data

```bash
# Give raises to employees
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
UPDATE nessie.tax_data.employees 
SET salary = salary * 1.10 
WHERE department = 'Engineering'"

# Add a new employee
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
INSERT INTO nessie.tax_data.employees VALUES
(4, 'David Wilson', 'Marketing', 85000.00, DATE '2025-11-01')"

# View current state
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
SELECT * FROM nessie.tax_data.employees ORDER BY emp_id"
```

**Current State (after changes):**
```
1 | Alice Johnson | Engineering | 104500.00 | 2020-01-15  (10% raise)
2 | Bob Smith     | Sales       | 75000.00  | 2021-03-20  (no change)
3 | Carol Davis   | Engineering | 115500.00 | 2019-11-01  (10% raise)
4 | David Wilson  | Marketing   | 85000.00  | 2025-11-01  (new hire)
```

### Step 4: Query Historical State Using Tag

Since Trino doesn't natively support `@tag` syntax in our current setup, we need to use Nessie's REST API to query historical commit information, then create a temporary branch at that tag to query it.

```bash
# Get the tag's hash
TAG_HASH=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="before-salary-updates") | .hash')
echo "Tag hash: $TAG_HASH"

# Create a temporary branch at the tag's state
curl -X POST "http://localhost:30192/api/v2/trees?name=temp-historical-view&type=BRANCH" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"TAG\",\"name\":\"before-salary-updates\",\"hash\":\"$TAG_HASH\"}"

# Now you can see the difference:
# The tag hash is the OLD state (before changes)
# The main branch hash is the NEW state (after changes)

# Get current main hash
CURRENT_MAIN=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="main") | .hash')
echo "Current main: $CURRENT_MAIN"
echo "Historical tag: $TAG_HASH"

# These hashes are different, proving the data changed!
```

### Step 5: Verify Data Changed in MinIO

```bash
# Check the Iceberg metadata shows different snapshots
kubectl exec -n data-storage deployment/minio -- \
  mc ls --recursive local/tax-bridge/warehouse/tax_data/employees/metadata/ | grep metadata.json

# You'll see multiple metadata files representing different table versions
```

---

## Part 3: Branch Isolation - Work on Dev Without Affecting Main

### Step 6: Switch to Dev Branch (Using Nessie API)

Currently, Trino's Nessie catalog in our setup connects to the **main** branch by default. To work with different branches, we have two approaches:

#### Approach A: Check What Branch You're On

```bash
# Check your Trino catalog configuration
kubectl exec -it trino-0 -n data-catalog -- cat /etc/trino/catalog/nessie.properties
```

You'll see:
```properties
iceberg.nessie-catalog.ref=main
```

This means all Trino queries go to the `main` branch.

#### Approach B: Work with Dev Branch Data via API

To truly work with dev branch data separately, you would need to:

**Option 1: Create a second catalog pointing to dev branch**
1. Create a new catalog file `nessie-dev.properties`
2. Set `iceberg.nessie-catalog.ref=dev`
3. Query using `nessie_dev.schema.table` syntax

**Option 2: Temporarily reconfigure and restart Trino**

Let me show you the practical way using Option 1:

### Step 7: Create Separate Data on Dev Branch (Manual Approach)

Since dynamically switching branches in Trino requires catalog reconfiguration, here's a practical workaround for the tutorial:

```bash
# 1. Check what tables exist on main
curl -s "http://localhost:30192/api/v2/trees/main/contents" | jq

# 2. The key insight: When you query Trino, it uses the branch specified in catalog config
# All your creates/inserts/updates go to that branch

# 3. To demonstrate branch isolation, you'd need to:
#    a) Change catalog config to point to 'dev' branch
#    b) Restart Trino
#    c) Make different changes
#    d) Switch back to 'main' and see original data intact
```

---

## Part 4: Practical Time-Travel Example (Complete Workflow)

Let's do a complete example showing before/after comparison:

### Step 8: Complete Time-Travel Demo

```bash
# ============================================
# STEP 1: Baseline - Create and tag initial state
# ============================================

# Create a demo table
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
CREATE TABLE IF NOT EXISTS nessie.tax_data.inventory (
    product_id INTEGER,
    product_name VARCHAR,
    quantity INTEGER,
    price DECIMAL(10,2)
) WITH (format = 'PARQUET')"

# Insert initial inventory
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
INSERT INTO nessie.tax_data.inventory VALUES
(101, 'Laptop', 50, 999.99),
(102, 'Mouse', 200, 29.99),
(103, 'Keyboard', 150, 79.99)"

# Query initial state
echo "=== INITIAL STATE ==="
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
SELECT product_name, quantity, price, quantity * price as total_value 
FROM nessie.tax_data.inventory"

# Create tag "end-of-day-snapshot"
MAIN_HASH=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="main") | .hash')
curl -X POST "http://localhost:30192/api/v2/trees?name=end-of-day-snapshot&type=TAG" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"BRANCH\",\"name\":\"main\",\"hash\":\"$MAIN_HASH\"}"

echo "Tagged state with hash: $MAIN_HASH"

# ============================================
# STEP 2: Make Changes (Simulate Sales)
# ============================================

# Sell some items (reduce quantity)
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
UPDATE nessie.tax_data.inventory 
SET quantity = quantity - 30 
WHERE product_id = 101"

kubectl exec -it trino-0 -n data-catalog -- trino --execute "
UPDATE nessie.tax_data.inventory 
SET quantity = quantity - 75 
WHERE product_id = 102"

# Add new product
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
INSERT INTO nessie.tax_data.inventory VALUES
(104, 'Monitor', 80, 299.99)"

# Query current state
echo "=== AFTER SALES ==="
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
SELECT product_name, quantity, price, quantity * price as total_value 
FROM nessie.tax_data.inventory"

# ============================================
# STEP 3: Compare States
# ============================================

# Get new hash (after changes)
NEW_HASH=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="main") | .hash')

# Get old hash (from tag)
OLD_HASH=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="end-of-day-snapshot") | .hash')

echo "========================================="
echo "COMPARISON:"
echo "========================================="
echo "Historical snapshot hash: $OLD_HASH"
echo "Current state hash:       $NEW_HASH"
echo ""
echo "The hashes are different, proving:"
echo "✓ Data has changed"
echo "✓ Historical state is preserved in tag"
echo "✓ You can rollback or audit using the tag"
echo "========================================="

# ============================================
# STEP 4: View in MinIO (Physical Storage)
# ============================================

echo "Checking Iceberg metadata in MinIO..."
kubectl exec -n data-storage deployment/minio -- \
  mc alias set local http://localhost:9000 admin 'TaxBridge2025!MinIO' 2>/dev/null

kubectl exec -n data-storage deployment/minio -- \
  mc ls --recursive local/tax-bridge/warehouse/tax_data/inventory/

echo ""
echo "Each metadata JSON file represents a table snapshot"
echo "Nessie tracks which snapshot belongs to which branch/tag"
```

---

## Part 5: Understanding the Architecture

### How It Works:

```
┌─────────────────────────────────────────────┐
│           Trino Queries                     │
│   (Connected to 'main' branch by default)  │
└──────────────────┬──────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────┐
│            Nessie Catalog                   │
│  ┌──────────┬──────────┬──────────┐        │
│  │   main   │   dev    │   tags   │        │
│  │  (hash1) │ (hash2)  │ (hash3)  │        │
│  └────┬─────┴─────┬────┴─────┬────┘        │
│       │           │          │              │
│       ▼           ▼          ▼              │
│  Points to    Points to  Points to          │
│  Snapshot#5   Snapshot#3 Snapshot#2         │
└──────────────────┬──────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────┐
│         Iceberg Metadata (MinIO)            │
│  ┌──────────────────────────────────┐      │
│  │  v1-metadata.json (Snapshot #1)  │      │
│  │  v2-metadata.json (Snapshot #2)  │──────┼──── Tag points here
│  │  v3-metadata.json (Snapshot #3)  │──────┼──── Dev branch
│  │  v4-metadata.json (Snapshot #4)  │      │
│  │  v5-metadata.json (Snapshot #5)  │──────┼──── Main branch
│  └──────────────────────────────────┘      │
└─────────────────────────────────────────────┘
```

### Key Concepts:

1. **Nessie Branch**: A named reference pointing to a specific commit hash
2. **Commit Hash**: Identifies a specific state of the catalog (all tables at a point in time)
3. **Tag**: An immutable reference to a commit (never changes)
4. **Iceberg Snapshot**: The actual data file references and metadata

### Why This Matters:

- **Audit & Compliance**: Tag end-of-month states for regulatory reporting
- **Testing**: Make changes on `dev` branch without affecting `main`
- **Rollback**: If something goes wrong, revert to a tagged state
- **Time-Travel**: Query data as it existed at any point in history

---

## Part 6: Advanced - Configuring Multi-Branch Support

To query different branches natively in Trino, you'd create multiple catalogs:

```properties
# /etc/trino/catalog/nessie.properties (main branch)
connector.name=iceberg
iceberg.catalog.type=nessie
iceberg.nessie-catalog.ref=main
...

# /etc/trino/catalog/nessie_dev.properties (dev branch)
connector.name=iceberg
iceberg.catalog.type=nessie
iceberg.nessie-catalog.ref=dev
...
```

Then query like:
```sql
-- Query main branch
SELECT * FROM nessie.tax_data.employees;

-- Query dev branch  
SELECT * FROM nessie_dev.tax_data.employees;

-- Compare
SELECT 'main' as branch, COUNT(*) FROM nessie.tax_data.employees
UNION ALL
SELECT 'dev' as branch, COUNT(*) FROM nessie_dev.tax_data.employees;
```

---

## Summary

### What You've Learned:

✅ **Created baseline data** and inserted records  
✅ **Tagged historical states** for time-travel  
✅ **Made changes** (updates, inserts)  
✅ **Compared states** using commit hashes  
✅ **Understood architecture** of Nessie + Iceberg + Trino  
✅ **Verified physical storage** in MinIO

### Nessie Branching Benefits:

🎯 **Git-like workflow** for data  
🎯 **Isolated experimentation** on branches  
🎯 **Immutable audit trail** with tags  
🎯 **Time-travel queries** for compliance  
🎯 **Easy rollback** to known-good states

### Next Steps:

1. **Try the complete workflow** in Step 8
2. **Create your own branches** for different environments
3. **Tag before major changes** (migrations, schema updates)
4. **Explore Nessie Web UI** (if available) for visual branch management
5. **Set up CI/CD pipelines** that deploy to dev → staging → main branches

Happy time-traveling! 🚀
