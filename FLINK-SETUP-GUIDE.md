# Flink Stream Processing Setup Guide

## Overview

This guide covers the deployment and usage of Apache Flink for stream processing in the Tax Bridge data platform. Flink is configured to work seamlessly with MinIO (S3 storage), Nessie (data catalog), and Iceberg (table format) for building real-time data pipelines.

---

## Architecture

```
┌──────────────────────────────────────────────────────────────────┐
│              Namespace: data-processing                          │
├──────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌────────────────────────────────────────────────────────┐     │
│  │  Flink JobManager (StatefulSet, 1 replica)             │     │
│  │  - Coordinates job execution                            │     │
│  │  - Web UI on port 8081 → NodePort 30810               │     │
│  │  - RPC endpoint for TaskManagers                        │     │
│  │  - Resources: 1Gi request, 1.5Gi limit                 │     │
│  └────────────────┬───────────────────────────────────────┘     │
│                   │                                              │
│                   │ (Job scheduling and coordination)            │
│                   │                                              │
│  ┌────────────────▼───────────────────────────────────────┐     │
│  │  Flink TaskManager (StatefulSet, 2 replicas)           │     │
│  │  - Execute job tasks                                    │     │
│  │  - 4 task slots per replica = 8 total slots            │     │
│  │  - Resources per pod: 2Gi request, 3Gi limit           │     │
│  │  - Total capacity: 8 parallel tasks, 6Gi memory        │     │
│  └────────────────┬───────────────────────────────────────┘     │
│                   │                                              │
└───────────────────┼──────────────────────────────────────────────┘
                    │
                    │ (State storage)
                    ▼
┌──────────────────────────────────────────────────────────────────┐
│  MinIO (data-storage namespace)                                  │
│  - s3://tax-bridge/flink-checkpoints/ (automatic state backups) │
│  - s3://tax-bridge/flink-savepoints/ (manual snapshots)         │
│  - s3://tax-bridge/warehouse/ (Iceberg table output)            │
└──────────────────────────────────────────────────────────────────┘
```

---

## Deployment

### Prerequisites

1. K3d cluster with Flink Web UI port mapping (30810)
2. MinIO deployed and accessible
3. Nessie catalog deployed (optional, for Iceberg integration)

### Deploy Flink

The deployment script handles everything automatically:

```bash
cd /Users/amit/Documents/git/tax-platform-infra
./kubernetes/deploy.sh
```

This will:
1. Create `data-processing` namespace
2. Deploy JobManager StatefulSet
3. Deploy TaskManager StatefulSet (2 replicas)
4. Expose Web UI via NodePort

### Manual Deployment

If you need to deploy components individually:

```bash
# 1. Create namespace
kubectl apply -f kubernetes/namespaces/namespaces.yaml

# 2. Deploy ConfigMap
kubectl apply -f kubernetes/flink/flink-configmap.yaml

# 3. Deploy JobManager
kubectl apply -f kubernetes/flink/flink-jobmanager-statefulset.yaml

# Wait for JobManager to be ready
kubectl wait --for=condition=ready pod/flink-jobmanager-0 -n data-processing --timeout=300s

# 4. Deploy TaskManagers
kubectl apply -f kubernetes/flink/flink-taskmanager-statefulset.yaml

# Wait for TaskManagers to be ready
kubectl wait --for=condition=ready pod/flink-taskmanager-0 -n data-processing --timeout=300s
kubectl wait --for=condition=ready pod/flink-taskmanager-1 -n data-processing --timeout=300s
```

### Verify Deployment

```bash
# Check all pods are running
kubectl get pods -n data-processing

# Expected output:
# NAME                     READY   STATUS    RESTARTS   AGE
# flink-jobmanager-0       1/1     Running   0          2m
# flink-taskmanager-0      1/1     Running   0          1m
# flink-taskmanager-1      1/1     Running   0          1m

# Check services
kubectl get svc -n data-processing

# Expected output:
# NAME                    TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)
# flink-jobmanager        ClusterIP   10.43.x.x       <none>        6123,6124,8081,9249
# flink-jobmanager-ui     NodePort    10.43.x.x       <none>        8081:30810/TCP
# flink-taskmanager       ClusterIP   None            <none>        6121,6122,9249
```

---

## Accessing Flink Web UI

### Web Browser

Open your browser and navigate to:
```
http://localhost:30810
```

### Features Available:

1. **Overview** - Cluster status, available task slots, running jobs
2. **Running Jobs** - List of currently executing jobs with metrics
3. **Completed Jobs** - Historical job information
4. **Task Managers** - TaskManager instances and their metrics
5. **Job Manager** - JobManager configuration and metrics
6. **Submit New Job** - Upload and run JAR files

---

## Configuration

### Key Configuration Parameters

Located in `kubernetes/flink/flink-configmap.yaml`:

```yaml
# JobManager Resources
jobmanager.memory.process.size: 1536m
jobmanager.memory.flink.size: 1024m

# TaskManager Resources
taskmanager.memory.process.size: 2048m
taskmanager.memory.flink.size: 1536m
taskmanager.numberOfTaskSlots: 4

# State Backend (RocksDB for production use)
state.backend: rocksdb
state.backend.incremental: true

# Checkpoint Configuration
state.checkpoints.dir: s3://tax-bridge/flink-checkpoints

# Savepoint Configuration
state.savepoints.dir: s3://tax-bridge/flink-savepoints

# S3 (MinIO) Configuration
s3.endpoint: http://minio.data-storage:9000
s3.path.style.access: true
s3.access-key: minioadmin
s3.secret-key: minioadmin123

# Restart Strategy
restart-strategy: fixed-delay
restart-strategy.fixed-delay.attempts: 3
restart-strategy.fixed-delay.delay: 10s
```

### Tuning for Your Environment

#### For Local Development (Mac M1/M4):
- JobManager: 1Gi-1.5Gi memory
- TaskManager: 2Gi-3Gi memory per pod
- 2 TaskManager replicas with 4 slots each = 8 total slots

#### For Production:
- JobManager: 2Gi-4Gi memory, HA enabled
- TaskManager: 4Gi-8Gi memory per pod
- Scale replicas based on workload (3-10 TaskManagers)
- Enable HA with ZooKeeper or Kubernetes HA

---

## Job Submission

### Method 1: Via Web UI

1. Open Web UI: http://localhost:30810
2. Click "Submit New Job"
3. Upload your JAR file
4. Set entry class and program arguments
5. Click "Submit"

### Method 2: Via CLI (Inside Pod)

```bash
# Access JobManager pod
kubectl exec -it flink-jobmanager-0 -n data-processing -- bash

# List running jobs
/opt/flink/bin/flink list

# Submit a job (example: WordCount)
/opt/flink/bin/flink run \
  /opt/flink/examples/streaming/WordCount.jar

# Submit with specific parallelism
/opt/flink/bin/flink run \
  --parallelism 4 \
  /opt/flink/examples/streaming/WordCount.jar

# Cancel a job
/opt/flink/bin/flink cancel <job-id>

# Stop with savepoint
/opt/flink/bin/flink stop \
  --savepointPath s3://tax-bridge/flink-savepoints \
  <job-id>
```

### Method 3: Via kubectl cp (Copy JAR to Pod)

```bash
# Copy your JAR to JobManager
kubectl cp your-app.jar \
  data-processing/flink-jobmanager-0:/tmp/your-app.jar

# Execute it
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink run /tmp/your-app.jar
```

---

## Flink SQL

### Interactive SQL Client

```bash
# Start SQL client
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/sql-client.sh
```

### Example: Iceberg Table Integration

```sql
-- Create Iceberg catalog
CREATE CATALOG nessie_catalog WITH (
  'type' = 'iceberg',
  'catalog-impl' = 'org.apache.iceberg.nessie.NessieCatalog',
  'uri' = 'http://nessie.data-catalog:19120/api/v2',
  'ref' = 'main',
  'warehouse' = 's3://tax-bridge/warehouse',
  'io-impl' = 'org.apache.iceberg.aws.s3.S3FileIO',
  's3.endpoint' = 'http://minio.data-storage:9000',
  's3.path-style-access' = 'true',
  's3.access-key-id' = 'minioadmin',
  's3.secret-access-key' = 'minioadmin123'
);

-- Use the catalog
USE CATALOG nessie_catalog;

-- Create a database
CREATE DATABASE IF NOT EXISTS tax_data;
USE tax_data;

-- Create an Iceberg table
CREATE TABLE tax_returns (
  fiscal_year INT,
  return_id STRING,
  taxpayer_name STRING,
  income DECIMAL(15, 2),
  tax_amount DECIMAL(15, 2),
  filing_date DATE,
  status STRING,
  PRIMARY KEY (fiscal_year, return_id) NOT ENFORCED
) WITH (
  'connector' = 'iceberg',
  'catalog-name' = 'nessie_catalog',
  'write.format.default' = 'parquet',
  'write.target-file-size-bytes' = '134217728'
);

-- Insert data
INSERT INTO tax_returns VALUES
  (2024, 'TR001', 'John Doe', 75000.00, 15000.00, DATE '2024-03-15', 'filed'),
  (2024, 'TR002', 'Jane Smith', 95000.00, 21000.00, DATE '2024-03-20', 'filed');

-- Query the table
SELECT * FROM tax_returns WHERE fiscal_year = 2024;

-- Query from Trino (for verification)
-- Open Trino CLI: kubectl exec -it trino-0 -n data-catalog -- trino
-- SELECT * FROM nessie.tax_data.tax_returns;
```

---

## Checkpoints and Savepoints

### Checkpoints (Automatic)

Checkpoints are automatic snapshots of job state, used for fault recovery.

**Configuration:**
```yaml
# Already configured in ConfigMap
state.checkpoints.dir: s3://tax-bridge/flink-checkpoints
```

**Enable in Your Job:**
```java
// Java API
StreamExecutionEnvironment env = StreamExecutionEnvironment.getExecutionEnvironment();
env.enableCheckpointing(60000); // Checkpoint every 60 seconds
env.getCheckpointConfig().setCheckpointingMode(CheckpointingMode.EXACTLY_ONCE);
```

**View Checkpoints:**
- Web UI → Running Jobs → Select Job → Checkpoints tab
- MinIO Console → Browse `tax-bridge/flink-checkpoints/`

### Savepoints (Manual)

Savepoints are manual snapshots, used for planned upgrades or testing.

**Create Savepoint:**
```bash
# Via CLI
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink savepoint \
  <job-id> \
  s3://tax-bridge/flink-savepoints/my-savepoint

# Via REST API
curl -X POST http://localhost:30810/jobs/<job-id>/savepoints \
  -H "Content-Type: application/json" \
  -d '{"target-directory": "s3://tax-bridge/flink-savepoints/my-savepoint"}'
```

**Restore from Savepoint:**
```bash
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink run \
  --fromSavepoint s3://tax-bridge/flink-savepoints/my-savepoint \
  /tmp/your-app.jar
```

**List Savepoints:**
```bash
# Via MinIO client
kubectl run mc-temp --rm -it --image=minio/mc --restart=Never -- sh
mc alias set local http://minio.data-storage:9000 minioadmin minioadmin123
mc ls -r local/tax-bridge/flink-savepoints/
```

---

## Example Use Cases

### Use Case 1: Real-Time CDC Pipeline

**Scenario:** Stream changes from PostgreSQL to Iceberg via Nessie

```sql
-- 1. Create source table (Debezium CDC)
CREATE TABLE postgres_cdc (
  id INT,
  name STRING,
  amount DECIMAL(10, 2),
  created_at TIMESTAMP(3),
  PRIMARY KEY (id) NOT ENFORCED
) WITH (
  'connector' = 'postgres-cdc',
  'hostname' = 'postgres-0.postgres.data-catalog',
  'port' = '5432',
  'username' = 'nessie',
  'password' = 'nessie123',
  'database-name' = 'nessie',
  'schema-name' = 'public',
  'table-name' = 'source_table',
  'decoding.plugin.name' = 'pgoutput'
);

-- 2. Create sink table (Iceberg)
CREATE TABLE nessie_catalog.tax_data.target_table (
  id INT,
  name STRING,
  amount DECIMAL(10, 2),
  created_at TIMESTAMP(3),
  ingestion_time TIMESTAMP(3),
  PRIMARY KEY (id) NOT ENFORCED
) WITH (
  'connector' = 'iceberg',
  'catalog-name' = 'nessie_catalog'
);

-- 3. Stream data from CDC to Iceberg
INSERT INTO nessie_catalog.tax_data.target_table
SELECT 
  id,
  name,
  amount,
  created_at,
  CURRENT_TIMESTAMP AS ingestion_time
FROM postgres_cdc;
```

### Use Case 2: Stream Aggregation

**Scenario:** Real-time tax return aggregations

```sql
-- Tumbling window aggregation
CREATE VIEW tax_summary AS
SELECT 
  TUMBLE_START(filing_date, INTERVAL '1' DAY) AS window_start,
  TUMBLE_END(filing_date, INTERVAL '1' DAY) AS window_end,
  status,
  COUNT(*) AS return_count,
  SUM(income) AS total_income,
  SUM(tax_amount) AS total_tax
FROM tax_returns
GROUP BY 
  TUMBLE(filing_date, INTERVAL '1' DAY),
  status;

-- Materialize results to Iceberg
INSERT INTO nessie_catalog.tax_data.daily_summary
SELECT * FROM tax_summary;
```

### Use Case 3: Late Data Handling

**Scenario:** Handle late-arriving tax returns

```sql
-- Configure watermark for late data
CREATE TABLE tax_returns_late (
  fiscal_year INT,
  return_id STRING,
  taxpayer_name STRING,
  income DECIMAL(15, 2),
  tax_amount DECIMAL(15, 2),
  filing_date TIMESTAMP(3),
  status STRING,
  WATERMARK FOR filing_date AS filing_date - INTERVAL '1' HOUR
) WITH (
  'connector' = 'kafka',
  'topic' = 'tax-returns',
  'properties.bootstrap.servers' = 'kafka:9092'
);

-- Process with allowed lateness
SELECT 
  HOP_START(filing_date, INTERVAL '1' HOUR, INTERVAL '1' DAY) AS window_start,
  COUNT(*) AS return_count
FROM tax_returns_late
GROUP BY HOP(filing_date, INTERVAL '1' HOUR, INTERVAL '1' DAY);
```

---

## Monitoring and Metrics

### Web UI Metrics

Access at http://localhost:30810:

1. **Cluster Overview**
   - Available Task Slots: 8/8
   - TaskManagers: 2
   - Running Jobs: X

2. **Job Metrics**
   - Records processed
   - Bytes sent/received
   - Backpressure indicators
   - Checkpoint statistics

3. **TaskManager Metrics**
   - CPU usage
   - Memory usage (heap/non-heap)
   - Network throughput
   - GC statistics

### Prometheus Integration

Flink exposes metrics on port 9249 (already configured):

```bash
# Check metrics endpoint
kubectl port-forward -n data-processing flink-jobmanager-0 9249:9249
curl http://localhost:9249/metrics
```

**Sample Prometheus scrape config:**
```yaml
scrape_configs:
  - job_name: 'flink-jobmanager'
    static_configs:
      - targets: ['flink-jobmanager.data-processing:9249']
  
  - job_name: 'flink-taskmanager'
    kubernetes_sd_configs:
      - role: pod
        namespaces:
          names:
            - data-processing
    relabel_configs:
      - source_labels: [__meta_kubernetes_pod_label_component]
        action: keep
        regex: taskmanager
```

### Logging

```bash
# JobManager logs
kubectl logs -f flink-jobmanager-0 -n data-processing

# TaskManager logs
kubectl logs -f flink-taskmanager-0 -n data-processing
kubectl logs -f flink-taskmanager-1 -n data-processing

# View logs for specific job
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  tail -f /opt/flink/log/flink-*-standalonesession-*.log
```

---

## Troubleshooting

### Issue: JobManager Not Starting

**Symptoms:**
```
Pod flink-jobmanager-0 in CrashLoopBackOff
```

**Solutions:**
```bash
# 1. Check logs
kubectl logs flink-jobmanager-0 -n data-processing

# 2. Check resources
kubectl describe pod flink-jobmanager-0 -n data-processing

# 3. Verify ConfigMap
kubectl get configmap flink-config -n data-processing -o yaml

# 4. Check MinIO connectivity
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  curl http://minio.data-storage:9000
```

### Issue: TaskManagers Not Connecting

**Symptoms:**
```
TaskManagers running but not showing in Web UI
```

**Solutions:**
```bash
# 1. Check TaskManager logs
kubectl logs flink-taskmanager-0 -n data-processing | grep -i "jobmanager"

# 2. Verify JobManager service
kubectl get svc flink-jobmanager -n data-processing

# 3. Test connectivity
kubectl exec -it flink-taskmanager-0 -n data-processing -- \
  nc -zv flink-jobmanager 6123

# 4. Check for port conflicts
kubectl get pods -n data-processing -o wide
```

### Issue: Checkpoint Failures

**Symptoms:**
```
Checkpoints failing with S3 errors
```

**Solutions:**
```bash
# 1. Verify MinIO bucket exists
kubectl run mc-temp --rm -it --image=minio/mc --restart=Never -- sh
mc alias set local http://minio.data-storage:9000 minioadmin minioadmin123
mc ls local/tax-bridge/

# 2. Create checkpoint directory if missing
mc mb local/tax-bridge/flink-checkpoints

# 3. Check S3 credentials in ConfigMap
kubectl get configmap flink-config -n data-processing -o yaml | grep -A5 "s3\."

# 4. Test S3 access from Flink pod
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  curl http://minio.data-storage:9000/tax-bridge/
```

### Issue: Out of Memory

**Symptoms:**
```
TaskManager killed by OOMKiller
```

**Solutions:**
```bash
# 1. Check current memory usage
kubectl top pod -n data-processing

# 2. Increase TaskManager memory
# Edit: kubernetes/flink/flink-taskmanager-statefulset.yaml
resources:
  requests:
    memory: "3Gi"  # Increase from 2Gi
  limits:
    memory: "4Gi"  # Increase from 3Gi

# 3. Reduce parallelism
# In your job, set lower parallelism to use fewer slots

# 4. Adjust memory configuration in ConfigMap
taskmanager.memory.process.size: 3072m
taskmanager.memory.flink.size: 2304m
```

### Issue: Job Submission Fails

**Symptoms:**
```
Job submission times out or fails
```

**Solutions:**
```bash
# 1. Check blob server configuration
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  grep -i blob /opt/flink/conf/flink-conf.yaml

# 2. Verify blob server port is accessible
kubectl port-forward -n data-processing flink-jobmanager-0 6124:6124
# Test upload via Web UI

# 3. Check disk space
kubectl exec -it flink-jobmanager-0 -n data-processing -- df -h

# 4. Increase upload timeouts
# In ConfigMap:
blob.fetch.timeout: 600000
web.timeout: 600000
```

---

## Resource Optimization

### Current Configuration (POC)

```yaml
JobManager:
  - CPU: 500m request, 1000m limit
  - Memory: 1Gi request, 1.5Gi limit
  - Storage: 5Gi

TaskManager (per pod):
  - CPU: 500m request, 1000m limit
  - Memory: 2Gi request, 3Gi limit
  - Storage: 10Gi per pod
  - Replicas: 2
  - Total: 6Gi memory, 8 task slots
```

### Recommended Production Configuration

```yaml
JobManager:
  - CPU: 1000m request, 2000m limit
  - Memory: 2Gi request, 4Gi limit
  - Replicas: 2 (HA mode)

TaskManager (per pod):
  - CPU: 2000m request, 4000m limit
  - Memory: 4Gi request, 8Gi limit
  - Replicas: 5-10 (based on workload)
  - Total: 40-80Gi memory, 20-40 task slots
```

---

## Next Steps

1. **Deploy Flink**: Run `./kubernetes/deploy.sh`
2. **Access Web UI**: Open http://localhost:30810
3. **Submit Test Job**: Try the WordCount example
4. **Integrate with Iceberg**: Create tables via Flink SQL
5. **Set Up CDC Pipeline**: Stream from PostgreSQL to Iceberg
6. **Monitor Performance**: Check metrics and logs
7. **Scale as Needed**: Adjust replicas and resources

---

## Useful Commands Quick Reference

```bash
# Deployment
kubectl apply -f kubernetes/flink/
kubectl get pods -n data-processing
kubectl get svc -n data-processing

# Access Web UI
open http://localhost:30810

# Access CLI
kubectl exec -it flink-jobmanager-0 -n data-processing -- bash

# Submit job
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink run /tmp/your-app.jar

# List jobs
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink list

# Cancel job
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink cancel <job-id>

# View logs
kubectl logs -f flink-jobmanager-0 -n data-processing
kubectl logs -f flink-taskmanager-0 -n data-processing

# Check metrics
kubectl port-forward -n data-processing flink-jobmanager-0 9249:9249
curl http://localhost:9249/metrics

# Cleanup
kubectl delete -f kubernetes/flink/
kubectl delete pvc -n data-processing --all
```

---

**For more information:**
- Flink Documentation: https://flink.apache.org/
- Iceberg Integration: https://iceberg.apache.org/docs/latest/flink/
- Nessie Catalog: https://projectnessie.org/

**Related Guides:**
- `NESSIE-ICEBERG-TUTORIAL.md` - Iceberg table management
- `TRINO-MULTI-CATALOG-SETUP.md` - Query engine configuration
- `DEPLOYMENT-SUCCESS.md` - Full stack deployment verification
