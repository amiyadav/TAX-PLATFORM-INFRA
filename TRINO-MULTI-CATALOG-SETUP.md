# Trino Multi-Catalog Setup for Nessie Branches

## Overview

This guide shows how to configure multiple Trino catalogs to query different Nessie branches and historical tags directly using SQL, without needing to reconfigure and restart Trino.

---

## Current Single-Catalog Limitation

**Current setup** (`kubernetes/trino/trino-configmap.yaml`):
```yaml
nessie.properties: |
  connector.name=iceberg
  iceberg.catalog.type=nessie
  iceberg.nessie-catalog.uri=http://nessie.data-catalog:19120/api/v2
  iceberg.nessie-catalog.ref=main  # ← Static reference
  iceberg.nessie-catalog.default-warehouse-dir=s3://tax-bridge/warehouse
  ...
```

**Problem:** Can only query data on the `main` branch. To query `dev` branch or historical tags, you need to:
1. Change the `ref` property
2. Restart Trino pod
3. Lose access to `main` branch data

---

## Solution: Multiple Catalogs

Configure separate catalogs for each branch/tag you want to query simultaneously.

### Step 1: Update ConfigMap

Edit `kubernetes/trino/trino-configmap.yaml` to add multiple catalog configurations:

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: trino-catalogs
  namespace: data-catalog
data:
  # Main branch catalog (production)
  nessie.properties: |
    connector.name=iceberg
    iceberg.catalog.type=nessie
    iceberg.nessie-catalog.uri=http://nessie.data-catalog:19120/api/v2
    iceberg.nessie-catalog.ref=main
    iceberg.nessie-catalog.default-warehouse-dir=s3://tax-bridge/warehouse
    iceberg.nessie-catalog.authentication.type=NONE
    fs.native-s3.enabled=true
    s3.endpoint=http://minio.data-storage:9000
    s3.region=us-east-1
    s3.path-style-access=true
    s3.aws-access-key=minioadmin
    s3.aws-secret-key=minioadmin123

  # Development branch catalog
  nessie_dev.properties: |
    connector.name=iceberg
    iceberg.catalog.type=nessie
    iceberg.nessie-catalog.uri=http://nessie.data-catalog:19120/api/v2
    iceberg.nessie-catalog.ref=dev
    iceberg.nessie-catalog.default-warehouse-dir=s3://tax-bridge/warehouse
    iceberg.nessie-catalog.authentication.type=NONE
    fs.native-s3.enabled=true
    s3.endpoint=http://minio.data-storage:9000
    s3.region=us-east-1
    s3.path-style-access=true
    s3.aws-access-key=minioadmin
    s3.aws-secret-key=minioadmin123

  # Staging branch catalog
  nessie_staging.properties: |
    connector.name=iceberg
    iceberg.catalog.type=nessie
    iceberg.nessie-catalog.uri=http://nessie.data-catalog:19120/api/v2
    iceberg.nessie-catalog.ref=staging
    iceberg.nessie-catalog.default-warehouse-dir=s3://tax-bridge/warehouse
    iceberg.nessie-catalog.authentication.type=NONE
    fs.native-s3.enabled=true
    s3.endpoint=http://minio.data-storage:9000
    s3.region=us-east-1
    s3.path-style-access=true
    s3.aws-access-key=minioadmin
    s3.aws-secret-key=minioadmin123

  # Historical snapshot catalog (configurable tag)
  nessie_history.properties: |
    connector.name=iceberg
    iceberg.catalog.type=nessie
    iceberg.nessie-catalog.uri=http://nessie.data-catalog:19120/api/v2
    iceberg.nessie-catalog.ref=morning-inventory  # ← Points to a tag
    iceberg.nessie-catalog.default-warehouse-dir=s3://tax-bridge/warehouse
    iceberg.nessie-catalog.authentication.type=NONE
    fs.native-s3.enabled=true
    s3.endpoint=http://minio.data-storage:9000
    s3.region=us-east-1
    s3.path-style-access=true
    s3.aws-access-key=minioadmin
    s3.aws-secret-key=minioadmin123

  # System catalogs (unchanged)
  jmx.properties: |
    connector.name=jmx

  tpch.properties: |
    connector.name=tpch
    tpch.splits-per-node=4
```

### Step 2: Apply Configuration

```bash
# Apply the updated ConfigMap
kubectl apply -f kubernetes/trino/trino-configmap.yaml

# Restart Trino to pick up new catalogs
kubectl rollout restart statefulset/trino -n data-catalog

# Wait for Trino to be ready
kubectl wait --for=condition=ready pod/trino-0 -n data-catalog --timeout=300s
```

### Step 3: Verify Catalogs

```bash
kubectl exec -it trino-0 -n data-catalog -- trino --execute "SHOW CATALOGS"
```

**Expected output:**
```
jmx
nessie          ← main branch
nessie_dev      ← dev branch
nessie_history  ← morning-inventory tag
nessie_staging  ← staging branch
system
tpch
```

---

## Usage Examples

### 1. Query Current Production Data
```sql
-- Query main branch
SELECT * FROM nessie.demo.inventory;
```

### 2. Query Development Branch
```sql
-- See what's in dev branch
SELECT * FROM nessie_dev.demo.inventory;
```

### 3. Query Historical Snapshot
```sql
-- Query data as of morning-inventory tag
SELECT * FROM nessie_history.demo.inventory;
```

### 4. Cross-Catalog Comparison
```sql
-- Compare current vs historical state
SELECT 
  'current' AS state,
  product_name,
  quantity,
  unit_price,
  total_value
FROM nessie.demo.inventory

UNION ALL

SELECT 
  'morning' AS state,
  product_name,
  quantity,
  unit_price,
  total_value
FROM nessie_history.demo.inventory

ORDER BY product_name, state;
```

**Expected output:**
```
state    | product_name | quantity | unit_price | total_value
---------|--------------|----------|------------|-------------
current  | Keyboard     | 150      | 79.99      | 11998.50
morning  | Keyboard     | 150      | 79.99      | 11998.50
current  | Laptop       | 20       | 999.99     | 19999.80
morning  | Laptop       | 50       | 999.99     | 49999.50  ← Changed
current  | Monitor      | 80       | 299.99     | 23999.20  ← New
current  | Mouse        | 125      | 29.99      | 3748.75
morning  | Mouse        | 200      | 29.99      | 5998.00   ← Changed
```

### 5. Branch Isolation Test
```sql
-- Create table on dev branch only
CREATE TABLE nessie_dev.demo.experiments AS
SELECT * FROM nessie.demo.inventory WHERE quantity < 100;

-- Verify it doesn't exist on main
SHOW TABLES IN nessie.demo;        -- Should NOT show 'experiments'
SHOW TABLES IN nessie_dev.demo;    -- Should show 'experiments'
```

### 6. Calculate Differences
```sql
-- Show what changed between morning and current state
WITH current_state AS (
  SELECT product_name, quantity FROM nessie.demo.inventory
),
morning_state AS (
  SELECT product_name, quantity FROM nessie_history.demo.inventory
)
SELECT 
  COALESCE(c.product_name, m.product_name) AS product_name,
  m.quantity AS morning_qty,
  c.quantity AS current_qty,
  c.quantity - m.quantity AS change
FROM current_state c
FULL OUTER JOIN morning_state m 
  ON c.product_name = m.product_name
WHERE c.quantity IS NULL 
   OR m.quantity IS NULL 
   OR c.quantity != m.quantity
ORDER BY product_name;
```

**Expected output:**
```
product_name | morning_qty | current_qty | change
-------------|-------------|-------------|--------
Laptop       | 50          | 20          | -30
Monitor      | NULL        | 80          | NULL   (new)
Mouse        | 200         | 125         | -75
```

---

## Advanced Configuration

### Dynamic Tag-Based Catalog

For frequently changing historical references, you can use a parameterized approach:

**Option 1: Multiple fixed historical catalogs**
```yaml
nessie_q1_2024.properties: |
  iceberg.nessie-catalog.ref=Q1-2024

nessie_q2_2024.properties: |
  iceberg.nessie-catalog.ref=Q2-2024
```

**Option 2: Session-based queries (Trino 420+)**

Some newer Trino versions support setting catalog properties at session level:
```sql
-- Set catalog to use specific tag (if supported)
SET SESSION nessie.ref = 'morning-inventory';
SELECT * FROM nessie.demo.inventory;
```

⚠️ **Note:** Session-level `ref` configuration support varies by Trino version. Check your version's documentation.

### Read-Only Catalogs for Production

To prevent accidental writes to production:

```yaml
nessie.properties: |
  connector.name=iceberg
  # ... existing properties ...
  # Note: Nessie connector doesn't have a built-in read-only mode
  # Implement at Nessie server level or use Trino access control
```

Instead, use Trino's **access control** rules:

**file-based-access-control.json:**
```json
{
  "catalogs": [
    {
      "catalog": "nessie",
      "allow": "read-only",
      "user": ".*"
    },
    {
      "catalog": "nessie",
      "allow": "all",
      "user": "admin|data_engineer"
    },
    {
      "catalog": "nessie_dev",
      "allow": "all",
      "user": ".*"
    }
  ]
}
```

---

## Operational Considerations

### Performance
- **Multiple catalogs:** Minimal overhead (catalog metadata is small)
- **Concurrent queries:** Each catalog maintains its own metadata cache
- **Memory usage:** ~50MB per active catalog (approximate)

### Best Practices

#### 1. Catalog Naming Convention
```
nessie          → production (main branch)
nessie_dev      → development branch
nessie_staging  → staging/QA branch
nessie_history  → latest historical tag
nessie_q1_2024  → quarterly snapshot
```

#### 2. Branch Strategy
```
main (production)     → nessie catalog
  ↳ dev               → nessie_dev catalog
  ↳ staging           → nessie_staging catalog
  ↳ feature/tax-calc  → (no dedicated catalog, query via dev)
```

#### 3. Tag Management
- **Daily tags:** Create automated daily snapshots
- **Historical catalog:** Update weekly to point to latest tag
- **Quarterly catalogs:** Create permanent quarterly snapshot catalogs

#### 4. Update Procedure
When you want to change which tag `nessie_history` points to:

```bash
# Update ConfigMap
kubectl edit configmap trino-catalogs -n data-catalog

# Change:
# iceberg.nessie-catalog.ref=morning-inventory
# To:
# iceberg.nessie-catalog.ref=afternoon-inventory

# Restart Trino
kubectl rollout restart statefulset/trino -n data-catalog
```

### Resource Allocation

For multi-catalog setup, consider increasing Trino resources:

```yaml
# trino-statefulset.yaml
resources:
  requests:
    memory: "2Gi"    # Increased from 1Gi
    cpu: "1000m"
  limits:
    memory: "3Gi"    # Increased from 1.5Gi
    cpu: "2000m"
```

Update JVM heap accordingly in `trino-configmap.yaml`:
```yaml
jvm.config: |
  -Xmx2304m   # 2.3GB (75% of 3GB limit)
```

---

## Testing the Setup

### Test Script

```bash
#!/bin/bash
# test-multi-catalog.sh

echo "=== Testing Multi-Catalog Setup ==="

# Test 1: List all catalogs
echo -e "\n1. Available catalogs:"
kubectl exec -it trino-0 -n data-catalog -- trino --execute "SHOW CATALOGS"

# Test 2: Query main branch
echo -e "\n2. Current inventory (main branch):"
kubectl exec -it trino-0 -n data-catalog -- trino --execute \
  "SELECT product_name, quantity FROM nessie.demo.inventory ORDER BY product_name"

# Test 3: Query historical tag
echo -e "\n3. Historical inventory (morning-inventory tag):"
kubectl exec -it trino-0 -n data-catalog -- trino --execute \
  "SELECT product_name, quantity FROM nessie_history.demo.inventory ORDER BY product_name"

# Test 4: Show schemas in each catalog
echo -e "\n4. Schemas in each catalog:"
for catalog in nessie nessie_dev nessie_staging nessie_history; do
  echo "  $catalog:"
  kubectl exec -it trino-0 -n data-catalog -- trino --execute \
    "SHOW SCHEMAS IN $catalog" | grep -v "information_schema"
done

# Test 5: Cross-catalog comparison
echo -e "\n5. Comparing current vs historical:"
kubectl exec -it trino-0 -n data-catalog -- trino --execute "
  SELECT 
    'Differences:' as analysis,
    COUNT(*) as affected_products
  FROM (
    SELECT product_name FROM nessie.demo.inventory
    EXCEPT
    SELECT product_name FROM nessie_history.demo.inventory
    UNION ALL
    SELECT product_name FROM nessie_history.demo.inventory
    EXCEPT
    SELECT product_name FROM nessie.demo.inventory
  ) differences
"

echo -e "\n=== Tests Complete ==="
```

Make it executable:
```bash
chmod +x test-multi-catalog.sh
./test-multi-catalog.sh
```

---

## Troubleshooting

### Issue: Catalog Not Appearing

**Symptoms:**
```sql
SHOW CATALOGS;
-- nessie_dev is missing
```

**Solutions:**
1. Verify ConfigMap was applied:
   ```bash
   kubectl get configmap trino-catalogs -n data-catalog -o yaml | grep "nessie_dev"
   ```

2. Check Trino logs:
   ```bash
   kubectl logs trino-0 -n data-catalog | grep -i "catalog"
   ```

3. Verify catalog file was mounted:
   ```bash
   kubectl exec -it trino-0 -n data-catalog -- ls -la /etc/trino/catalog/
   ```

4. Restart Trino:
   ```bash
   kubectl rollout restart statefulset/trino -n data-catalog
   ```

### Issue: "Nessie ref not found"

**Symptoms:**
```
Query failed: Nessie ref 'staging' not found
```

**Cause:** The branch/tag doesn't exist in Nessie yet.

**Solution:**
Create the missing branch/tag:
```bash
# Get current main hash
MAIN_HASH=$(curl -s http://localhost:30192/api/v2/trees/branch/main | \
  grep -o '"hash":"[^"]*"' | cut -d'"' -f4)

# Create staging branch
curl -X POST "http://localhost:30192/api/v2/trees?name=staging&type=BRANCH" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"BRANCH\",\"name\":\"main\",\"hash\":\"$MAIN_HASH\"}"
```

### Issue: Connection Timeout to Nessie

**Symptoms:**
```
Unable to connect to Nessie at http://nessie.data-catalog:19120/api/v2
```

**Solutions:**
1. Verify Nessie is running:
   ```bash
   kubectl get pods -n data-catalog | grep nessie
   ```

2. Check Nessie service:
   ```bash
   kubectl get svc nessie -n data-catalog
   ```

3. Test connectivity from Trino pod:
   ```bash
   kubectl exec -it trino-0 -n data-catalog -- curl http://nessie.data-catalog:19120/api/v2/config
   ```

---

## Summary

### What You Get
✅ **Multiple branches queryable** simultaneously  
✅ **Historical tags accessible** via SQL  
✅ **No restart needed** to switch between branches  
✅ **Side-by-side comparison** queries  
✅ **Branch isolation** for testing  

### Next Steps
1. Update `trino-configmap.yaml` with additional catalogs
2. Apply changes and restart Trino
3. Create necessary branches/tags in Nessie
4. Test cross-catalog queries
5. Implement automated tag creation for compliance

### Production Checklist
- [ ] Define catalog naming convention
- [ ] Create required branches in Nessie
- [ ] Configure access control rules
- [ ] Set up automated tagging (daily/quarterly)
- [ ] Document catalog usage for team
- [ ] Monitor resource usage with multiple catalogs
- [ ] Create alerting for catalog connectivity issues

---

**Ready to implement?** Follow Step 1-3 above to enable multi-catalog querying in your environment!
