# Flink Stream Processing

## Overview

Apache Flink deployment for real-time stream processing in the Tax Bridge data platform. This setup uses StatefulSets for production-grade deployment with persistent state storage.

## Components

### JobManager (StatefulSet)
- **Purpose**: Coordinates job execution and manages cluster
- **Replicas**: 1
- **Resources**: 1Gi/1.5Gi memory, 500m/1000m CPU
- **Storage**: 5Gi persistent volume
- **Ports**:
  - 6123: RPC endpoint
  - 6124: Blob server (JAR uploads)
  - 8081: Web UI
  - 9249: Prometheus metrics

### TaskManager (StatefulSet)
- **Purpose**: Execute job tasks in parallel
- **Replicas**: 2
- **Task Slots**: 4 per replica (8 total)
- **Resources**: 2Gi/3Gi memory, 500m/1000m CPU per pod
- **Storage**: 10Gi persistent volume per replica
- **Ports**:
  - 6121: Data port
  - 6122: RPC endpoint
  - 9249: Prometheus metrics

### Services
1. **flink-jobmanager** (ClusterIP)
   - Internal access to JobManager

2. **flink-jobmanager-ui** (NodePort 30810)
   - External access to Web UI
   - URL: http://localhost:30810

3. **flink-taskmanager** (Headless)
   - Internal communication between TaskManagers

## Configuration

### State Backend
- **Type**: RocksDB (production-grade)
- **Checkpoints**: `s3://tax-bridge/flink-checkpoints`
- **Savepoints**: `s3://tax-bridge/flink-savepoints`
- **Incremental**: Enabled for efficient checkpointing

### S3 Integration (MinIO)
- **Endpoint**: http://minio.data-storage:9000
- **Bucket**: tax-bridge
- **Path Style Access**: Enabled
- **Credentials**: minioadmin/minioadmin123

### Resource Allocation
```
Total Capacity:
- 8 task slots (2 TaskManagers × 4 slots)
- 6 GB memory (2 × 3GB limit)
- 2 CPU cores (2 × 1 core limit)
```

## Deployment

### Quick Start
```bash
# Deploy entire stack (recommended)
cd /Users/amit/Documents/git/tax-platform-infra
./kubernetes/deploy.sh

# Or deploy Flink only
kubectl apply -f flink-configmap.yaml
kubectl apply -f flink-jobmanager-statefulset.yaml
kubectl apply -f flink-taskmanager-statefulset.yaml
```

### Verify Deployment
```bash
kubectl get pods -n data-processing
kubectl get svc -n data-processing
```

### Access Web UI
```bash
open http://localhost:30810
```

## Usage Examples

### Submit Example Job
```bash
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink run \
  /opt/flink/examples/streaming/WordCount.jar
```

### List Running Jobs
```bash
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink list
```

### Create Savepoint
```bash
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink savepoint <job-id> \
  s3://tax-bridge/flink-savepoints/my-savepoint
```

### Flink SQL Client
```bash
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/sql-client.sh
```

## Integration with Data Platform

### Iceberg Table Output
```sql
CREATE CATALOG nessie_catalog WITH (
  'type' = 'iceberg',
  'catalog-impl' = 'org.apache.iceberg.nessie.NessieCatalog',
  'uri' = 'http://nessie.data-catalog:19120/api/v2',
  'ref' = 'main',
  'warehouse' = 's3://tax-bridge/warehouse'
);

CREATE TABLE nessie_catalog.tax_data.processed_returns (
  return_id STRING,
  taxpayer_name STRING,
  processed_amount DECIMAL(15, 2),
  processing_time TIMESTAMP(3)
) WITH ('connector' = 'iceberg');
```

### CDC from PostgreSQL
```sql
CREATE TABLE postgres_cdc (
  id INT,
  data STRING,
  PRIMARY KEY (id) NOT ENFORCED
) WITH (
  'connector' = 'postgres-cdc',
  'hostname' = 'postgres-0.postgres.data-catalog',
  'port' = '5432',
  'username' = 'nessie',
  'password' = 'nessie123',
  'database-name' = 'nessie',
  'table-name' = 'source_table'
);
```

## Monitoring

### Prometheus Metrics
```bash
kubectl port-forward -n data-processing flink-jobmanager-0 9249:9249
curl http://localhost:9249/metrics
```

### Logs
```bash
# JobManager logs
kubectl logs -f flink-jobmanager-0 -n data-processing

# TaskManager logs
kubectl logs -f flink-taskmanager-0 -n data-processing
```

### Web UI Metrics
- Overview: http://localhost:30810/#/overview
- Running Jobs: http://localhost:30810/#/job/running
- Task Managers: http://localhost:30810/#/taskmanager

## Troubleshooting

### Check Cluster Status
```bash
kubectl get pods -n data-processing -o wide
kubectl describe pod flink-jobmanager-0 -n data-processing
```

### Test MinIO Connectivity
```bash
kubectl exec -it flink-jobmanager-0 -n data-processing -- \
  curl http://minio.data-storage:9000
```

### View Configuration
```bash
kubectl get configmap flink-config -n data-processing -o yaml
```

### Restart Components
```bash
# Restart JobManager
kubectl rollout restart statefulset/flink-jobmanager -n data-processing

# Restart TaskManagers
kubectl rollout restart statefulset/flink-taskmanager -n data-processing
```

## Scaling

### Scale TaskManagers
```bash
# Increase to 3 replicas (12 task slots total)
kubectl scale statefulset/flink-taskmanager -n data-processing --replicas=3

# Decrease to 1 replica (4 task slots total)
kubectl scale statefulset/flink-taskmanager -n data-processing --replicas=1
```

### Adjust Resources
Edit `flink-taskmanager-statefulset.yaml`:
```yaml
resources:
  requests:
    memory: "4Gi"  # Increase memory
    cpu: "1000m"
  limits:
    memory: "6Gi"
    cpu: "2000m"
```

Then apply:
```bash
kubectl apply -f flink-taskmanager-statefulset.yaml
kubectl rollout restart statefulset/flink-taskmanager -n data-processing
```

## Cleanup

```bash
# Delete Flink resources
kubectl delete -f flink-taskmanager-statefulset.yaml
kubectl delete -f flink-jobmanager-statefulset.yaml
kubectl delete -f flink-configmap.yaml

# Delete persistent data
kubectl delete pvc -n data-processing --all
```

## Files

- `flink-configmap.yaml` - Flink configuration and logging
- `flink-jobmanager-statefulset.yaml` - JobManager deployment and service
- `flink-taskmanager-statefulset.yaml` - TaskManager deployment and service

## Documentation

See `FLINK-SETUP-GUIDE.md` in the root directory for comprehensive documentation including:
- Detailed architecture
- Job submission methods
- Checkpoints and savepoints
- Integration examples
- Troubleshooting guide

## Next Steps

1. Deploy Flink cluster
2. Access Web UI to verify deployment
3. Submit test job (WordCount example)
4. Integrate with Iceberg for table output
5. Set up CDC pipeline from PostgreSQL
6. Monitor job execution and metrics
7. Scale based on workload requirements

## Resources

- Flink Documentation: https://flink.apache.org/
- Flink Kubernetes: https://nightlies.apache.org/flink/flink-docs-stable/docs/deployment/resource-providers/native_kubernetes/
- Iceberg Connector: https://iceberg.apache.org/docs/latest/flink/
