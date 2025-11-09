# Nessie Catalog

## Overview

Nessie is a transactional catalog for data lakes, providing Git-like version control for Apache Iceberg tables. It enables branch-based development, time-travel queries, and safe data transformations.

## Architecture

- **Version Store**: JDBC (PostgreSQL)
- **Catalog Backend**: S3 (MinIO)
- **Warehouse Location**: `s3://tax-bridge/warehouse`
- **Namespace**: `nessie`

## Components

### 1. postgres-deployment.yaml
PostgreSQL database for Nessie metadata:
- Stores branch and tag information
- Maintains table metadata versions
- Handles commit history
- Storage: 20Gi (scalable for production)
- Performance tuned for catalog operations

### 2. nessie-configmap.yaml
Configuration for Nessie:
- JDBC connection to PostgreSQL
- S3 endpoint configuration (MinIO)
- Catalog warehouse location
- Performance tuning parameters
- CORS settings for local development

### 3. nessie-deployment.yaml
Main Nessie application:
- REST API server
- Web UI
- Integrates with MinIO for object storage
- Health checks and monitoring

## Configuration

### Local Development
```yaml
Replicas: 1
Resources:
  CPU: 500m-2000m
  Memory: 1Gi-2Gi
Authentication: Disabled
TLS: Disabled
```

### Production (On-Premise)
```yaml
Replicas: 2-3 (for HA)
Resources:
  CPU: 2000m-4000m
  Memory: 4Gi-8Gi
Authentication: Enabled (OIDC)
TLS: Enabled
```

## Access Information

### Nessie API
- **Local URL**: http://localhost:30192/api/v2
- **Cluster Internal**: http://nessie.nessie.svc.cluster.local:19120

### Nessie Web UI
- **Local URL**: http://localhost:30192

### PostgreSQL (Internal Only)
- **Host**: postgres.nessie.svc.cluster.local
- **Port**: 5432
- **Database**: nessie
- **Username**: nessie
- **Password**: NessieTaxBridge2025!

## Usage Examples

### REST API

```bash
# Get configuration
curl http://localhost:30192/api/v2/config | jq

# List all references (branches/tags)
curl http://localhost:30192/api/v2/trees | jq

# Create a new branch
curl -X POST http://localhost:30192/api/v2/trees/branch/dev \
  -H "Content-Type: application/json" \
  -d '{"name":"dev","reference":"main"}' | jq

# Get branch details
curl http://localhost:30192/api/v2/trees/branch/dev | jq

# List tables on a branch
curl http://localhost:30192/api/v2/trees/branch/main/entries | jq

# Create a tag
curl -X POST http://localhost:30192/api/v2/trees/tag/v1.0.0 \
  -H "Content-Type: application/json" \
  -d '{"name":"v1.0.0","reference":"main"}' | jq
```

### Python Client

```python
from pynessie.client import NessieClient

# Initialize client
client = NessieClient(uri="http://localhost:30192/api/v2")

# List branches
refs = client.list_references()
for ref in refs:
    print(f"{ref.name}: {ref.hash}")

# Create a branch
client.create_reference(
    reference_name="dev",
    source_ref_name="main"
)

# Get default branch
default_branch = client.get_default_branch()
print(f"Default branch: {default_branch.name}")

# List entries on main branch
entries = client.list_entries(ref="main")
for entry in entries:
    print(f"{entry.name}: {entry.type}")
```

### Apache Spark Integration

```python
from pyspark.sql import SparkSession

# Create Spark session with Nessie catalog
spark = SparkSession.builder \
    .appName("TaxBridge") \
    .config("spark.jars.packages", 
            "org.apache.iceberg:iceberg-spark-runtime-3.4_2.12:1.4.2,"
            "org.projectnessie.nessie-integrations:nessie-spark-extensions-3.4_2.12:0.74.0") \
    .config("spark.sql.extensions", 
            "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions,"
            "org.projectnessie.spark.extensions.NessieSparkSessionExtensions") \
    .config("spark.sql.catalog.nessie", "org.apache.iceberg.spark.SparkCatalog") \
    .config("spark.sql.catalog.nessie.uri", "http://localhost:30192/api/v2") \
    .config("spark.sql.catalog.nessie.ref", "main") \
    .config("spark.sql.catalog.nessie.authentication.type", "NONE") \
    .config("spark.sql.catalog.nessie.catalog-impl", 
            "org.apache.iceberg.nessie.NessieCatalog") \
    .config("spark.sql.catalog.nessie.warehouse", "s3://tax-bridge/warehouse") \
    .config("spark.sql.catalog.nessie.io-impl", 
            "org.apache.iceberg.aws.s3.S3FileIO") \
    .config("spark.hadoop.fs.s3a.endpoint", "http://localhost:30900") \
    .config("spark.hadoop.fs.s3a.access.key", "admin") \
    .config("spark.hadoop.fs.s3a.secret.key", "TaxBridge2025!MinIO") \
    .config("spark.hadoop.fs.s3a.path.style.access", "true") \
    .getOrCreate()

# Use Nessie catalog
spark.sql("USE nessie")

# Create a namespace (database)
spark.sql("CREATE NAMESPACE IF NOT EXISTS tax_data")

# Create a table
spark.sql("""
    CREATE TABLE IF NOT EXISTS nessie.tax_data.transactions (
        id BIGINT,
        amount DECIMAL(10,2),
        transaction_date DATE,
        customer_id STRING
    ) USING iceberg
    PARTITIONED BY (transaction_date)
""")

# Insert data
spark.sql("""
    INSERT INTO nessie.tax_data.transactions 
    VALUES (1, 100.50, DATE '2025-01-01', 'CUST001')
""")

# Query data
df = spark.sql("SELECT * FROM nessie.tax_data.transactions")
df.show()

# Switch to dev branch
spark.sql("USE REFERENCE dev IN nessie")

# Make changes on dev branch
spark.sql("""
    INSERT INTO nessie.tax_data.transactions 
    VALUES (2, 200.75, DATE '2025-01-02', 'CUST002')
""")

# Merge dev to main (would be done via API or CLI)
```

### Trino/Presto Integration

```sql
-- Configure Nessie catalog in Trino
-- File: /etc/trino/catalog/nessie.properties
connector.name=iceberg
iceberg.catalog.type=nessie
nessie.uri=http://nessie.nessie.svc.cluster.local:19120/api/v2
nessie.ref=main
nessie.authentication.type=NONE
fs.native-s3.enabled=true
s3.endpoint=http://minio.minio-tenant.svc.cluster.local:9000
s3.path-style-access=true
s3.access-key=admin
s3.secret-key=TaxBridge2025!MinIO

-- Query from Trino
USE nessie.tax_data;
SELECT * FROM transactions WHERE transaction_date >= DATE '2025-01-01';
```

## Branching Workflows

### Development Workflow

```bash
# Create feature branch
curl -X POST http://localhost:30192/api/v2/trees/branch/feature-new-schema \
  -H "Content-Type: application/json" \
  -d '{"name":"feature-new-schema","reference":"main"}' | jq

# Work on feature branch in Spark
spark.sql("USE REFERENCE feature-new-schema IN nessie")

# Make changes...

# Create tag for release
curl -X POST http://localhost:30192/api/v2/trees/tag/release-v1.0 \
  -H "Content-Type: application/json" \
  -d '{"name":"release-v1.0","reference":"main"}' | jq
```

### Time Travel

```python
# Query data as it was at a specific commit
from pynessie.client import NessieClient

client = NessieClient(uri="http://localhost:30192/api/v2")

# Get commit history
log = client.get_log(ref="main", max_records=10)
for entry in log:
    print(f"Commit: {entry.hash[:8]} - {entry.message}")

# Query at specific commit
spark.sql(f"USE REFERENCE main AT COMMIT '{commit_hash}' IN nessie")
df = spark.sql("SELECT * FROM nessie.tax_data.transactions")
```

## Monitoring

### Health Checks
```bash
# Liveness probe
curl http://localhost:30192/api/v2/config

# Application health
curl http://localhost:30192/health/live

# Readiness
curl http://localhost:30192/health/ready
```

### Logs
```bash
# View Nessie logs
kubectl logs -n nessie -l app=nessie -f

# View PostgreSQL logs
kubectl logs -n nessie -l app=postgres -f

# Check init container logs (wait-for-postgres)
kubectl logs -n nessie <nessie-pod-name> -c wait-for-postgres
```

### Metrics
Nessie exposes metrics in OpenMetrics format for Prometheus scraping.

## Performance Tuning

### PostgreSQL Configuration
The PostgreSQL deployment includes production-grade settings:
- Connection pooling (5-20 connections)
- Optimized shared_buffers (256MB)
- Efficient cache settings
- WAL configuration for durability

### Nessie Configuration
- Connection pool settings in `nessie-configmap.yaml`
- Cache capacity: 10000 entries
- Garbage collection enabled for table cleanup

## Troubleshooting

### Nessie Not Starting

```bash
# Check pod status
kubectl get pod -n nessie -l app=nessie

# Describe pod
kubectl describe pod -n nessie -l app=nessie

# Check logs
kubectl logs -n nessie -l app=nessie -f

# Check if PostgreSQL is ready
kubectl exec -n nessie -it $(kubectl get pod -n nessie -l app=postgres -o name) -- \
  psql -U nessie -c "SELECT version();"
```

### PostgreSQL Connection Issues

```bash
# Check PostgreSQL status
kubectl get pod -n nessie -l app=postgres

# Test PostgreSQL connection
kubectl exec -n nessie -it $(kubectl get pod -n nessie -l app=postgres -o name) -- \
  pg_isready -U nessie

# Check PostgreSQL logs
kubectl logs -n nessie -l app=postgres -f
```

### Cannot Create Tables

```bash
# Check MinIO connectivity from Nessie pod
kubectl exec -n nessie -it $(kubectl get pod -n nessie -l app=nessie -o name) -- \
  curl -v http://minio.minio-tenant.svc.cluster.local:9000

# Verify S3 credentials
kubectl get secret -n nessie nessie-secret -o yaml

# Check Nessie configuration
kubectl get configmap -n nessie nessie-config -o yaml
```

### Database Migration Issues

```bash
# Check Nessie startup logs for migration errors
kubectl logs -n nessie -l app=nessie | grep -i migration

# Manually connect to PostgreSQL
kubectl port-forward -n nessie svc/postgres 5432:5432

# In another terminal
psql -h localhost -U nessie -d nessie
\dt  # List tables
```

## Backup and Recovery

### PostgreSQL Backup

```bash
# Backup PostgreSQL database
kubectl exec -n nessie $(kubectl get pod -n nessie -l app=postgres -o name) -- \
  pg_dump -U nessie nessie > nessie-backup-$(date +%Y%m%d).sql

# Restore PostgreSQL database
kubectl exec -i -n nessie $(kubectl get pod -n nessie -l app=postgres -o name) -- \
  psql -U nessie nessie < nessie-backup-20250102.sql
```

### Table Data Backup
Table data is stored in MinIO/S3. Use MinIO replication or backup tools for data protection.

## Migration to Production

### High Availability Setup

1. **Increase Nessie Replicas**
   ```yaml
   replicas: 3
   ```

2. **PostgreSQL HA**
   - Use PostgreSQL Operator for replication
   - Or use managed PostgreSQL service

3. **Enable Authentication**
   ```properties
   nessie.server.authentication.enabled=true
   nessie.server.authentication.type=OIDC
   ```

4. **Enable TLS**
   - Configure TLS certificates
   - Update endpoints to use HTTPS

### Security Hardening

- [ ] Enable OIDC/OAuth authentication
- [ ] Implement authorization rules
- [ ] Enable TLS/SSL
- [ ] Use external secrets management
- [ ] Configure network policies
- [ ] Implement audit logging
- [ ] Set up regular backups
- [ ] Enable database encryption

## References

- Nessie Documentation: https://projectnessie.org/
- Apache Iceberg: https://iceberg.apache.org/
- Nessie Python Client: https://py.projectnessie.org/
- Spark Integration: https://projectnessie.org/tools/spark/
