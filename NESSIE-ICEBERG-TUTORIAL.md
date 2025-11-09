# Learning Guide: Nessie Catalog with Iceberg Tables on MinIO

## Overview
This guide will teach you how to work with **Nessie** (data catalog with Git-like versioning) and **Apache Iceberg** (table format) using **Trino** as the query engine and **MinIO** as the object storage.

## 🎯 What You'll Learn
1. Connect to Trino and query Nessie catalogs
2. Create Iceberg tables with Nessie versioning
3. Insert and query data in Iceberg tables
4. Work with Nessie branches (like Git branches)
5. Use Nessie tags for snapshots
6. Time-travel queries with Nessie
7. Merge branches and handle conflicts

## 📋 Prerequisites
- Infrastructure deployed (MinIO, Nessie, PostgreSQL, Trino)
- K3d cluster running
- Basic SQL knowledge

---

## Part 1: Connecting to Trino

### 1.1 Access Trino CLI Inside Pod
```bash
# Connect to Trino CLI
kubectl exec -it trino-0 -n data-catalog -- trino

# Or execute single commands
kubectl exec -it trino-0 -n data-catalog -- trino --execute "SHOW CATALOGS"
```

### 1.2 Verify Available Catalogs
```sql
SHOW CATALOGS;
```

**Expected Output:**
```
 Catalog
---------
 nessie
 system
```

- **nessie**: Iceberg catalog backed by Nessie (versioned)
- **system**: Built-in Trino catalog for metadata

### 1.3 Explore Nessie Catalog
```sql
-- Show available schemas in Nessie
SHOW SCHEMAS IN nessie;

-- The catalog starts empty
-- You'll see only 'information_schema'
```

---

## Part 2: Creating Your First Iceberg Table

### 2.1 Create a Schema (Database)
```sql
-- Create a schema called 'tax_data'
CREATE SCHEMA nessie.tax_data;

-- Verify it was created
SHOW SCHEMAS IN nessie;
```

### 2.2 Create an Iceberg Table
```sql
-- Switch to the tax_data schema
USE nessie.tax_data;

-- Create a simple tax returns table
CREATE TABLE tax_returns (
    return_id BIGINT,
    taxpayer_name VARCHAR,
    fiscal_year INTEGER,
    gross_income DECIMAL(15,2),
    tax_paid DECIMAL(15,2),
    filing_date DATE,
    return_status VARCHAR
) WITH (
    format = 'PARQUET',
    partitioning = ARRAY['fiscal_year']
);

-- Verify table was created
SHOW TABLES IN nessie.tax_data;
```

**What Just Happened?**
- Trino created an Iceberg table
- Nessie registered the table in its catalog
- Metadata is stored in PostgreSQL
- Data files will be stored in MinIO (s3://tax-bridge/warehouse)
- Table is partitioned by `fiscal_year` for better query performance

### 2.3 Insert Sample Data
```sql
-- Insert some sample tax returns
INSERT INTO tax_returns VALUES
(1, 'John Doe', 2024, 75000.00, 12500.00, DATE '2024-04-15', 'Filed'),
(2, 'Jane Smith', 2024, 120000.00, 28000.00, DATE '2024-04-10', 'Filed'),
(3, 'Bob Johnson', 2024, 95000.00, 18500.00, DATE '2024-03-30', 'Filed'),
(4, 'Alice Brown', 2023, 68000.00, 10200.00, DATE '2023-04-12', 'Filed'),
(5, 'Charlie Wilson', 2023, 150000.00, 35000.00, DATE '2023-04-01', 'Filed');

-- Query the data
SELECT * FROM tax_returns ORDER BY fiscal_year DESC, return_id;
```

---

## Part 3: Understanding Nessie Branches

### 3.1 Check Current Branch
Nessie works like Git - you're always on a branch (default is `main`).

```sql
-- In Trino, you can see the branch using system tables
SELECT * FROM nessie.information_schema.tables WHERE table_schema = 'tax_data';
```

### 3.2 Query Nessie API for Branch Information
```bash
# From your local machine, query Nessie REST API
curl http://localhost:30192/api/v2/trees | jq

# Expected output shows 'main' branch
```

### 3.3 Create a Development Branch
Nessie branches allow you to experiment without affecting production data!

```bash
# First, get the current hash of main branch
MAIN_HASH=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="main") | .hash')
echo "Main branch hash: $MAIN_HASH"

# Create a new branch called 'dev' from 'main'
curl -X POST "http://localhost:30192/api/v2/trees?name=dev&type=BRANCH" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"BRANCH\",\"name\":\"main\",\"hash\":\"$MAIN_HASH\"}"

# Verify branches
curl -s http://localhost:30192/api/v2/trees | jq '.references[] | {name: .name, type: .type}'
```

**Expected Output:**
```json
{
  "name": "dev",
  "type": "BRANCH"
}
{
  "name": "main",
  "type": "BRANCH"
}
```

### 3.4 Switch to Development Branch in Trino
To query data from a different branch, you can use Nessie's branch syntax:

```sql
-- Query from main branch (default)
SELECT COUNT(*) as returns_on_main FROM tax_returns;

-- To query from 'dev' branch, we need to create a new catalog or use Nessie API
-- For now, let's work with the REST API to manipulate branches
```

---

## Part 4: Working with Nessie Tags

Tags are like Git tags - immutable snapshots of your catalog at a specific point in time.

### 4.1 Create a Tag (Snapshot)
```bash
# Get the current hash of main branch
MAIN_HASH=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="main") | .hash')
echo "Main branch hash: $MAIN_HASH"

# Create a tag called 'Q1-2024' at the current main state
curl -X POST "http://localhost:30192/api/v2/trees?name=Q1-2024&type=TAG" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"BRANCH\",\"name\":\"main\",\"hash\":\"$MAIN_HASH\"}"

# List all tags
curl -s http://localhost:30192/api/v2/trees | jq '.references[] | select(.type=="TAG")'
```

### 4.2 Purpose of Tags
- **Compliance**: Preserve exact state of data for auditing
- **Reproducibility**: Re-run queries on historical snapshots
- **Rollback Points**: Mark known-good states before risky changes

---

## Part 5: Time-Travel Queries with Nessie

One of Nessie's most powerful features is time-travel - querying data as it existed at a specific point in time.

### 5.1 Make Changes to Your Data
```sql
-- Update some records
UPDATE tax_returns
SET return_status = 'Audited'
WHERE return_id IN (1, 3);

-- Insert more data
INSERT INTO tax_returns VALUES
(6, 'David Lee', 2024, 200000.00, 45000.00, DATE '2024-04-20', 'Filed');

-- View current state
SELECT * FROM tax_returns ORDER BY return_id;
```

### 5.2 Query Historical State
```bash
# Get the commit history on main branch
curl -s http://localhost:30192/api/v2/trees | jq '.references[] | select(.name=="main")'

# To query a previous state, you would get a specific commit hash from the history
# For now, let's create a tag before making changes, then compare

# Tag the current state
CURRENT_HASH=$(curl -s http://localhost:30192/api/v2/trees | jq -r '.references[] | select(.name=="main") | .hash')
curl -X POST "http://localhost:30192/api/v2/trees?name=before-updates&type=TAG" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"BRANCH\",\"name\":\"main\",\"hash\":\"$CURRENT_HASH\"}"

# Now make changes in Trino (update/insert data)
# Then you can compare the tagged state with current state
```

---

## Part 6: Advanced: Working with Multiple Schemas

### 6.1 Create Additional Schemas
```sql
-- Create schemas for different business domains
CREATE SCHEMA nessie.compliance;
CREATE SCHEMA nessie.analytics;

-- Create a table in compliance schema
USE nessie.compliance;

CREATE TABLE audit_log (
    audit_id BIGINT,
    table_name VARCHAR,
    operation VARCHAR,
    user_name VARCHAR,
    audit_timestamp TIMESTAMP
);

-- Insert audit data
INSERT INTO audit_log VALUES
(1, 'tax_returns', 'CREATE', 'admin', TIMESTAMP '2024-11-06 10:00:00'),
(2, 'tax_returns', 'INSERT', 'data_loader', TIMESTAMP '2024-11-06 10:05:00');
```

### 6.2 Cross-Schema Queries
```sql
-- Query across schemas
SELECT 
    t.fiscal_year,
    COUNT(t.return_id) as num_returns,
    SUM(t.tax_paid) as total_tax
FROM nessie.tax_data.tax_returns t
INNER JOIN nessie.compliance.audit_log a 
    ON a.table_name = 'tax_returns'
WHERE a.operation = 'INSERT'
GROUP BY t.fiscal_year;
```

---

## Part 7: Verifying Data in MinIO

### 7.1 Check MinIO for Iceberg Files
```bash
# Connect to MinIO pod
kubectl exec -n data-storage deployment/minio -- \
  mc alias set local http://localhost:9000 admin 'TaxBridge2025!MinIO'

# List warehouse directory
kubectl exec -n data-storage deployment/minio -- \
  mc ls --recursive local/tax-bridge/warehouse/

# You should see Iceberg metadata and data files:
# - metadata/ (Iceberg metadata JSON files)
# - data/ (Parquet data files partitioned by fiscal_year)
```

### 7.2 Understanding Iceberg File Structure
```bash
# View detailed file structure
kubectl exec -n data-storage deployment/minio -- \
  mc tree local/tax-bridge/warehouse/tax_data/tax_returns/
```

**Typical Structure:**
```
tax_returns/
├── metadata/
│   ├── v1.metadata.json
│   ├── v2.metadata.json
│   └── snap-xxxx.avro
└── data/
    ├── fiscal_year=2023/
    │   └── 00000-0-xxx.parquet
    └── fiscal_year=2024/
        ├── 00000-1-xxx.parquet
        └── 00001-1-xxx.parquet
```

---

## Part 8: Nessie Catalog Queries

### 8.1 View Nessie Metadata
```sql
-- View all content in Nessie catalog
SELECT * FROM nessie."information_schema".tables;

-- View table details
SELECT * FROM nessie."information_schema".columns 
WHERE table_schema = 'tax_data' AND table_name = 'tax_returns';
```

### 8.2 Table Properties
```sql
-- View Iceberg-specific properties
SHOW CREATE TABLE nessie.tax_data.tax_returns;
```

---

## Part 9: Best Practices

### 9.1 Partitioning Strategy
```sql
-- Good: Partition by commonly filtered columns
CREATE TABLE transactions (
    txn_id BIGINT,
    amount DECIMAL(15,2),
    txn_date DATE,
    region VARCHAR
) WITH (
    format = 'PARQUET',
    partitioning = ARRAY['region', 'year(txn_date)']
);

-- Queries on partitioned columns are fast
SELECT * FROM transactions 
WHERE region = 'US' AND txn_date >= DATE '2024-01-01';
```

### 9.2 Branching Workflow
```
main (production)
  ├── dev (development work)
  ├── staging (pre-production testing)
  └── hotfix (emergency fixes)
```

### 9.3 Tagging Strategy
```bash
# Tag before major changes
curl -X POST http://localhost:30192/api/v2/trees/tag/before-migration -H "Content-Type: application/json" -d '{"name":"before-migration"}'

# Tag after successful deployments
curl -X POST http://localhost:30192/api/v2/trees/tag/release-2024-11-06 -H "Content-Type: application/json" -d '{"name":"release-2024-11-06"}'
```

---

## Part 10: Common Use Cases

### 10.1 Data Pipeline Testing
```sql
-- Create test branch
-- INSERT test data
-- Run transformations
-- Verify results
-- If good: merge to main
-- If bad: delete branch (no impact on production)
```

### 10.2 Auditing & Compliance
```sql
-- Query historical state for compliance reports
-- Tag end-of-month/quarter states
-- Preserve audit trails with immutable tags
```

### 10.3 Schema Evolution
```sql
-- Add columns without breaking existing queries
ALTER TABLE nessie.tax_data.tax_returns 
ADD COLUMN taxpayer_id VARCHAR;

-- Iceberg handles schema evolution gracefully
-- Old data files don't need rewriting
```

---

## 🎓 Summary

You've learned:
- ✅ Create and query Iceberg tables via Trino
- ✅ Store data in MinIO with S3-compatible interface
- ✅ Version control your data catalog with Nessie
- ✅ Use branches for dev/test/prod workflows
- ✅ Create immutable snapshots with tags
- ✅ Query historical data with time-travel
- ✅ Verify data storage in MinIO

## 🚀 Next Steps

1. **Experiment with Complex Queries**
   - Joins across multiple tables
   - Aggregations with window functions
   - CTEs (Common Table Expressions)

2. **Explore Branch Merging**
   - Work on dev branch
   - Test changes
   - Merge back to main

3. **Set Up Data Pipelines**
   - Use Apache Airflow for orchestration
   - Schedule regular data loads
   - Implement data quality checks

4. **Integrate with BI Tools**
   - Connect Superset/Metabase to Trino
   - Build dashboards on Iceberg tables
   - Enable self-service analytics

## 📚 Quick Reference Commands

```bash
# Trino CLI
kubectl exec -it trino-0 -n data-catalog -- trino

# List catalogs
SHOW CATALOGS;

# Create schema
CREATE SCHEMA nessie.my_schema;

# Create table
CREATE TABLE nessie.my_schema.my_table (...) WITH (format='PARQUET');

# Nessie API - List branches
curl http://localhost:30192/api/v2/trees | jq

# Nessie API - Create branch
curl -X POST http://localhost:30192/api/v2/trees/branch/my-branch -H "Content-Type: application/json" -d '{"name":"my-branch"}'

# MinIO - List files
kubectl exec -n data-storage deployment/minio -- mc ls local/tax-bridge/warehouse/
```

Happy querying! 🎉
