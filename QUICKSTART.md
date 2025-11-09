# Tax Bridge Infrastructure - Quick Start Guide

## 🚀 Quick Deploy

```bash
cd /Users/amit/Documents/git/tax-platform-infra
./kubernetes/deploy.sh
```

## 📋 Prerequisites Checklist

- [x] Docker Desktop installed and running
- [x] Kubernetes enabled in Docker Desktop
- [x] kubectl installed
- [x] Sufficient resources (CPU: 4+, Memory: 8GB+, Disk: 50GB+)

## 🔗 Access URLs (After Deployment)

| Service | URL | Credentials |
|---------|-----|-------------|
| **MinIO Console** | http://localhost:30901 | Username: `admin`<br>Password: `TaxBridge2025!MinIO` |
| **MinIO API** | http://localhost:30900 | Access Key: `admin`<br>Secret Key: `TaxBridge2025!MinIO` |
| **Nessie API** | http://localhost:30192/api/v2 | No auth (local dev) |
| **Nessie UI** | http://localhost:30192 | No auth (local dev) |

## 📦 Warehouse Configuration

```
Bucket: tax-bridge
Warehouse Location: s3://tax-bridge/warehouse
```

## 🛠️ Common Commands

### Verify Deployment
```bash
kubectl get pods -n minio-tenant
kubectl get pods -n nessie
```

### View Logs
```bash
# MinIO
kubectl logs -n minio-tenant -l app=minio -f

# Nessie
kubectl logs -n nessie -l app=nessie -f

# PostgreSQL
kubectl logs -n nessie -l app=postgres -f
```

### Test MinIO
```bash
# Via console (open in browser)
open http://localhost:30901

# Via curl
curl http://localhost:30900/minio/health/live

# Via AWS CLI
aws --endpoint-url http://localhost:30900 s3 ls s3://tax-bridge/
```

### Test Nessie
```bash
# Get config
curl http://localhost:30192/api/v2/config | jq

# List branches
curl http://localhost:30192/api/v2/trees | jq

# Create dev branch
curl -X POST http://localhost:30192/api/v2/trees/branch/dev \
  -H "Content-Type: application/json" \
  -d '{"name":"dev","reference":"main"}' | jq
```

### Restart Services
```bash
# Restart MinIO
kubectl rollout restart deployment/minio -n minio-tenant

# Restart Nessie
kubectl rollout restart deployment/nessie -n nessie

# Restart PostgreSQL
kubectl rollout restart deployment/postgres -n nessie
```

### Scale Services
```bash
# Scale Nessie (for testing HA)
kubectl scale deployment/nessie -n nessie --replicas=2
```

## 🧹 Cleanup

```bash
./kubernetes/cleanup.sh
```

## 🐛 Troubleshooting Quick Fixes

### Pods Not Starting
```bash
# Check events
kubectl get events -n minio-tenant --sort-by='.lastTimestamp'
kubectl get events -n nessie --sort-by='.lastTimestamp'

# Describe pod
kubectl describe pod <pod-name> -n <namespace>
```

### Storage Issues
```bash
# Check PVCs
kubectl get pvc -n minio-tenant
kubectl get pvc -n nessie

# Check storage classes
kubectl get storageclass
```

### Network Issues
```bash
# Port forward services directly
kubectl port-forward -n minio-tenant svc/minio 9000:9000
kubectl port-forward -n minio-tenant svc/minio-console 9001:9001
kubectl port-forward -n nessie svc/nessie 19120:19120
```

### MinIO Bucket Not Created
```bash
# Check init job
kubectl get job -n minio-tenant
kubectl logs -n minio-tenant job/minio-init

# Re-run init job
kubectl delete job minio-init -n minio-tenant
kubectl apply -f kubernetes/minio/minio-init-job.yaml
```

### Nessie Can't Connect to PostgreSQL
```bash
# Test PostgreSQL
kubectl exec -n nessie -it $(kubectl get pod -n nessie -l app=postgres -o name) -- \
  psql -U nessie -c "SELECT 1"

# Check PostgreSQL ready
kubectl exec -n nessie -it $(kubectl get pod -n nessie -l app=postgres -o name) -- \
  pg_isready -U nessie
```

## 📚 Integration Examples

### Python + Nessie
```python
from pynessie.client import NessieClient

client = NessieClient(uri="http://localhost:30192/api/v2")
branches = client.list_references()
print([ref.name for ref in branches])
```

### Python + MinIO (boto3)
```python
import boto3

s3 = boto3.client(
    's3',
    endpoint_url='http://localhost:30900',
    aws_access_key_id='admin',
    aws_secret_access_key='TaxBridge2025!MinIO'
)

# List buckets
print(s3.list_buckets())

# Upload file
s3.upload_file('local.txt', 'tax-bridge', 'warehouse/data.txt')
```

### Spark + Nessie + MinIO
```python
spark = SparkSession.builder \
    .config("spark.sql.catalog.nessie", "org.apache.iceberg.spark.SparkCatalog") \
    .config("spark.sql.catalog.nessie.uri", "http://localhost:30192/api/v2") \
    .config("spark.sql.catalog.nessie.warehouse", "s3://tax-bridge/warehouse") \
    .config("spark.hadoop.fs.s3a.endpoint", "http://localhost:30900") \
    .config("spark.hadoop.fs.s3a.access.key", "admin") \
    .config("spark.hadoop.fs.s3a.secret.key", "TaxBridge2025!MinIO") \
    .config("spark.hadoop.fs.s3a.path.style.access", "true") \
    .getOrCreate()
```

## 📖 Documentation

- Main README: [README.md](../README.md)
- MinIO Guide: [kubernetes/minio/README.md](kubernetes/minio/README.md)
- Nessie Guide: [kubernetes/nessie/README.md](kubernetes/nessie/README.md)
- Architecture Notes: [setup.txt](../setup.txt)

## 🎯 Next Steps

1. ✅ MinIO + Nessie deployed
2. ⬜ Deploy Trino for SQL queries
3. ⬜ Deploy Apache Flink for stream processing
4. ⬜ Deploy Apache Airflow for orchestration
5. ⬜ Deploy OpenMetadata for data discovery
6. ⬜ Set up monitoring (Prometheus + Grafana)
7. ⬜ Implement CI/CD with ArgoCD/Flux

## 🔐 Security Notes

**Local Development:**
- Simple authentication for ease of use
- No TLS (plain HTTP)
- Default credentials (change for production!)

**Production Checklist:**
- [ ] Change all default passwords
- [ ] Enable TLS/SSL
- [ ] Implement OIDC authentication
- [ ] Use external secrets management (Vault)
- [ ] Configure network policies
- [ ] Enable audit logging
- [ ] Set up regular backups
- [ ] Implement disaster recovery

## 💡 Tips

1. **Resource Management**: Adjust resource limits in deployment files based on your machine's capacity
2. **Storage**: Increase PVC sizes if you plan to store large datasets
3. **Monitoring**: Check logs regularly during initial setup
4. **Backup**: Always backup PostgreSQL database before major changes
5. **Branching**: Use Nessie branches for development/testing workflows

## 🆘 Get Help

If you encounter issues:
1. Check pod status: `kubectl get pods -n <namespace>`
2. View logs: `kubectl logs -n <namespace> <pod-name>`
3. Check events: `kubectl get events -n <namespace>`
4. Refer to detailed README files in each component directory

---

**Ready to deploy?** Run `./kubernetes/deploy.sh` to get started! 🚀
