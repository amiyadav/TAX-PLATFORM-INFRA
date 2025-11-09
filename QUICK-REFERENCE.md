# 🚀 Nessie Quick Reference Card

## Essential Commands

### View All Branches and Tags
```bash
curl http://localhost:30192/api/v2/trees | python3 -m json.tool
```

### Get Current Main Branch Hash
```bash
curl -s http://localhost:30192/api/v2/trees/branch/main | grep -o '"hash":"[^"]*"' | cut -d'"' -f4
```

### Create a Tag
```bash
# Get current hash
HASH=$(curl -s http://localhost:30192/api/v2/trees/branch/main | grep -o '"hash":"[^"]*"' | cut -d'"' -f4)

# Create tag
curl -X POST "http://localhost:30192/api/v2/trees?name=my-snapshot&type=TAG" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"TAG\",\"name\":\"main\",\"hash\":\"$HASH\"}"
```

### Create a Branch
```bash
# Get current hash
HASH=$(curl -s http://localhost:30192/api/v2/trees/branch/main | grep -o '"hash":"[^"]*"' | cut -d'"' -f4)

# Create branch
curl -X POST "http://localhost:30192/api/v2/trees?name=dev&type=BRANCH" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"BRANCH\",\"name\":\"main\",\"hash\":\"$HASH\"}"
```

---

## Trino SQL Queries

### Query Current Data
```sql
SELECT * FROM nessie.demo.inventory;
```

### View Snapshot History
```sql
SELECT 
  committed_at, 
  snapshot_id, 
  operation,
  summary['total-records'] as total_records
FROM nessie.demo."inventory$snapshots" 
ORDER BY committed_at DESC;
```

### Query Specific Snapshot
```sql
-- Get snapshot_id from above query first
SELECT * FROM nessie.demo.inventory 
FOR VERSION AS OF 5179688158822125289;
```

### Show All Tables in Catalog
```sql
SHOW TABLES IN nessie.demo;
```

### Table Schema
```sql
DESCRIBE nessie.demo.inventory;
```

---

## Demo Script

### Run Time-Travel Demo
```bash
cd /Users/amit/Documents/git/tax-platform-infra
./demo-nessie-time-travel.sh
```

### Clean Up Demo Data
```bash
kubectl exec -it trino-0 -n data-catalog -- trino --execute \
  "DROP TABLE IF EXISTS nessie.demo.inventory"
```

---

## Trino Web UI

### Access Web UI
```
http://localhost:30180/ui
```

**Features:**
- Query editor with auto-complete
- Query history
- Cluster metrics
- Running queries monitoring

---

## Multi-Catalog Setup (Future)

### After Setup, Query Different Branches
```sql
-- Main branch (production)
SELECT * FROM nessie.demo.inventory;

-- Dev branch
SELECT * FROM nessie_dev.demo.inventory;

-- Historical tag
SELECT * FROM nessie_history.demo.inventory;

-- Compare current vs historical
SELECT 'current' as state, * FROM nessie.demo.inventory
UNION ALL
SELECT 'historical' as state, * FROM nessie_history.demo.inventory
ORDER BY product_name, state;
```

**Setup Guide:** See `TRINO-MULTI-CATALOG-SETUP.md`

---

## Verification Commands

### Check All Services Running
```bash
kubectl get pods -n data-catalog
kubectl get pods -n data-storage
```

### Test Nessie API
```bash
curl http://localhost:30192/api/v2/config
```

### Test MinIO
```bash
curl http://localhost:30900/minio/health/live
```

### Test Trino
```bash
kubectl exec -it trino-0 -n data-catalog -- trino --execute "SHOW CATALOGS"
```

### View Trino Logs
```bash
kubectl logs trino-0 -n data-catalog --tail=50 -f
```

---

## Troubleshooting

### Issue: Tag Creation Fails with 404
**Cause:** Nessie API v2 requires correct endpoint  
**Solution:** Use `/api/v2/trees?name=X&type=TAG` with hash in payload

### Issue: "Table not found" in Trino
**Cause:** Table doesn't exist or wrong schema  
**Solution:** 
```sql
SHOW SCHEMAS IN nessie;
SHOW TABLES IN nessie.demo;
```

### Issue: Cannot Query Historical Tag Directly
**Cause:** Single catalog setup (ref=main)  
**Solution:** Either:
1. Query by Iceberg snapshot ID
2. Set up multi-catalog (see guide)

### Issue: Trino Pod Restarting
**Cause:** Likely memory issue  
**Solution:** Check logs:
```bash
kubectl logs trino-0 -n data-catalog --previous
```

---

## Documentation Reference

| Guide | Purpose |
|-------|---------|
| `IMPLEMENTATION-SUMMARY.md` | Executive overview and status |
| `NESSIE-BRANCHING-PRACTICAL-GUIDE.md` | Hands-on step-by-step guide |
| `TIME-TRAVEL-DEMO-RESULTS.md` | Demo analysis and insights |
| `TRINO-MULTI-CATALOG-SETUP.md` | Production multi-catalog config |
| `NESSIE-ICEBERG-TUTORIAL.md` | Complete learning tutorial |
| `TRINO-WEB-UI-GUIDE.md` | Web UI usage guide |

---

## Infrastructure Access

| Service | URL | Purpose |
|---------|-----|---------|
| Trino Web UI | http://localhost:30180/ui | Query interface |
| MinIO Console | http://localhost:30901 | Storage management |
| Nessie API | http://localhost:30192/api/v2 | Catalog API |

**Credentials:**
- MinIO: `minioadmin` / `minioadmin123`
- Trino: No auth required (development)

---

## Common Workflows

### Daily Snapshot Creation
```bash
#!/bin/bash
DATE=$(date +%Y%m%d)
HASH=$(curl -s http://localhost:30192/api/v2/trees/branch/main | grep -o '"hash":"[^"]*"' | cut -d'"' -f4)

curl -X POST "http://localhost:30192/api/v2/trees?name=daily-$DATE&type=TAG" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"TAG\",\"name\":\"main\",\"hash\":\"$HASH\"}"

echo "Created tag: daily-$DATE"
```

### Create Development Branch
```bash
HASH=$(curl -s http://localhost:30192/api/v2/trees/branch/main | grep -o '"hash":"[^"]*"' | cut -d'"' -f4)

curl -X POST "http://localhost:30192/api/v2/trees?name=dev-$(date +%Y%m%d)&type=BRANCH" \
  -H "Content-Type: application/json" \
  -d "{\"type\":\"BRANCH\",\"name\":\"main\",\"hash\":\"$HASH\"}"
```

### Verify Data Integrity
```sql
-- Check row count across snapshots
SELECT 
  snapshot_id,
  committed_at,
  summary['total-records'] as records
FROM nessie.demo."inventory$snapshots"
ORDER BY committed_at;
```

---

## Key Concepts

**Branch:** Mutable reference that moves with new commits (like Git branch)
- Use for: development, staging, production isolation
- Can be updated, merged, deleted

**Tag:** Immutable reference pointing to specific commit (like Git tag)
- Use for: compliance snapshots, quarterly reports, audit trails
- Cannot be changed once created

**Commit Hash:** Unique identifier for a specific state of data
- Every change creates new hash
- Compare hashes to detect changes

**Snapshot:** Iceberg's internal versioning mechanism
- Created on every table operation
- Metadata describes table state at that point
- Nessie tracks which snapshot each branch/tag uses

---

## Best Practices

1. **Tagging Strategy**
   - Daily tags for operational recovery
   - Monthly tags for compliance
   - Quarterly tags kept forever
   - Event-based tags (deployments, migrations)

2. **Branch Strategy**
   - `main`: production data
   - `dev`: development and testing
   - `staging`: pre-production validation
   - `feature/*`: experimental changes

3. **Query Performance**
   - Query current state on main branch (fastest)
   - Use tags for historical queries (indexed)
   - Limit snapshot metadata queries to recent data

4. **Storage Management**
   - Monitor MinIO usage regularly
   - Implement snapshot retention policy
   - Archive old tags to cold storage

---

## Support Resources

**In This Repo:**
- All documentation in `/Users/amit/Documents/git/tax-platform-infra/`
- Demo script: `demo-nessie-time-travel.sh`
- Kubernetes configs: `kubernetes/` directory

**External Resources:**
- Nessie Docs: https://projectnessie.org/
- Iceberg Docs: https://iceberg.apache.org/
- Trino Docs: https://trino.io/docs/current/

---

**Last Updated:** 2025-11-07  
**Version:** 1.0  
**Environment:** K3d on macOS M1
