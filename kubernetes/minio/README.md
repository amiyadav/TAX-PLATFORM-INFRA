# MinIO Object Storage

## Overview

MinIO is a high-performance, S3-compatible object storage solution used as the primary data lake storage for the Tax Bridge platform.

## Architecture

- **Deployment Type**: Single-node (local dev), Distributed (production)
- **Storage Backend**: Kubernetes PersistentVolume
- **Access**: S3-compatible API
- **Warehouse Location**: `s3://tax-bridge/warehouse`

## Components

### 1. minio-deployment.yaml
Main MinIO deployment with:
- Secret for credentials
- PersistentVolumeClaim (50Gi for local, scalable for production)
- Deployment with resource limits
- Services (API on port 9000, Console on port 9001)

### 2. minio-init-job.yaml
Kubernetes Job that initializes MinIO:
- Creates `tax-bridge` bucket
- Creates `warehouse` directory structure
- Enables versioning for data protection
- Runs on startup to ensure proper configuration

### 3. operator-install.yaml (Future)
For production deployment with MinIO Operator:
- Distributed setup with erasure coding
- Automatic drive management
- Built-in TLS and user management

## Configuration

### Local Development
```yaml
Storage: 50Gi (hostpath)
Replicas: 1
Resources:
  CPU: 500m-2000m
  Memory: 1Gi-4Gi
```

### Production (On-Premise)
```yaml
Storage: 1Ti+ per node (Ceph, NFS, or local)
Replicas: 4+ nodes (distributed)
Resources:
  CPU: 2000m-8000m
  Memory: 8Gi-32Gi
```

## Access Information

### MinIO Console
- **Local URL**: http://localhost:30901
- **Username**: admin
- **Password**: TaxBridge2025!MinIO (change for production)

### MinIO API (S3)
- **Local Endpoint**: http://localhost:30900
- **Cluster Internal**: http://minio.minio-tenant.svc.cluster.local:9000
- **Access Key**: admin
- **Secret Key**: TaxBridge2025!MinIO

## Usage Examples

### AWS CLI
```bash
# Configure AWS CLI
aws configure set aws_access_key_id admin
aws configure set aws_secret_access_key TaxBridge2025!MinIO

# List buckets
aws --endpoint-url http://localhost:30900 s3 ls

# List objects in tax-bridge bucket
aws --endpoint-url http://localhost:30900 s3 ls s3://tax-bridge/

# Upload a file
aws --endpoint-url http://localhost:30900 s3 cp file.txt s3://tax-bridge/warehouse/

# Download a file
aws --endpoint-url http://localhost:30900 s3 cp s3://tax-bridge/warehouse/file.txt .
```

### Python boto3
```python
import boto3

s3_client = boto3.client(
    's3',
    endpoint_url='http://localhost:30900',
    aws_access_key_id='admin',
    aws_secret_access_key='TaxBridge2025!MinIO'
)

# List buckets
response = s3_client.list_buckets()
print(response['Buckets'])

# Upload file
s3_client.upload_file('local_file.txt', 'tax-bridge', 'warehouse/data.txt')

# Download file
s3_client.download_file('tax-bridge', 'warehouse/data.txt', 'downloaded.txt')
```

### Spark Configuration
```python
spark.conf.set("spark.hadoop.fs.s3a.endpoint", "http://minio.minio-tenant.svc.cluster.local:9000")
spark.conf.set("spark.hadoop.fs.s3a.access.key", "admin")
spark.conf.set("spark.hadoop.fs.s3a.secret.key", "TaxBridge2025!MinIO")
spark.conf.set("spark.hadoop.fs.s3a.path.style.access", "true")
spark.conf.set("spark.hadoop.fs.s3a.impl", "org.apache.hadoop.fs.s3a.S3AFileSystem")
```

## Monitoring

### Health Checks
```bash
# Check MinIO health
curl http://localhost:30900/minio/health/live

# Check readiness
curl http://localhost:30900/minio/health/ready
```

### Metrics
MinIO exposes Prometheus metrics at:
```
http://localhost:30900/minio/v2/metrics/cluster
```

### Logs
```bash
# View MinIO logs
kubectl logs -n minio-tenant -l app=minio -f

# View init job logs
kubectl logs -n minio-tenant job/minio-init
```

## Troubleshooting

### Pod Not Starting
```bash
# Check pod status
kubectl get pod -n minio-tenant -l app=minio

# Describe pod
kubectl describe pod -n minio-tenant -l app=minio

# Check logs
kubectl logs -n minio-tenant -l app=minio
```

### Cannot Access Console
```bash
# Check service
kubectl get svc -n minio-tenant

# Port forward if NodePort not working
kubectl port-forward -n minio-tenant svc/minio-console 9001:9001
```

## References

- MinIO Documentation: https://min.io/docs/
- MinIO Operator: https://min.io/docs/minio/kubernetes/upstream/
