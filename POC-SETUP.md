# Tax Bridge Infrastructure - POC Configuration

## 🎯 POC Setup for Mac M4 (16GB RAM, 60GB SSD)

This is a **minimal configuration** designed for Proof of Concept (POC) testing before deploying to your in-house data center.

## 📊 Resource Allocation Summary

### Total Resources Required
- **CPU**: ~0.5 cores (500m)
- **Memory**: ~1.1GB RAM
- **Storage**: ~15GB disk space

### Component Breakdown

| Component | CPU Request | CPU Limit | Memory Request | Memory Limit | Storage |
|-----------|-------------|-----------|----------------|--------------|---------|
| MinIO | 100m | 500m | 256Mi | 512Mi | 10Gi |
| Nessie | 200m | 500m | 256Mi | 512Mi | - |
| PostgreSQL | 100m | 500m | 128Mi | 256Mi | 5Gi |
| **TOTAL** | **400m** | **1500m** | **640Mi** | **1.25Gi** | **15Gi** |

This leaves plenty of headroom on your Mac M4 for other applications and the OS.

## 🐳 Docker Images Used

```yaml
MinIO: minio/minio:latest
MinIO Operator: minio/operator:v5.0.18-arm64  # For future use
Nessie: ghcr.io/projectnessie/nessie:0.95.0
PostgreSQL: postgres:15
```

## 🚀 Quick Deploy

```bash
cd /Users/amit/Documents/git/tax-platform-infra
./kubernetes/deploy.sh
```

## 📝 Configuration Notes

### MinIO (Object Storage)
- **Storage**: 10Gi (minimal for POC)
- **Memory**: 256Mi-512Mi
- **CPU**: 100m-500m
- **Features**: Basic S3 API, Console UI
- **Optimizations**: Removed Prometheus metrics, reduced API limits

### Nessie (Catalog)
- **Memory**: 256Mi-512Mi
- **CPU**: 200m-500m
- **JVM Heap**: 256m-512m (reduced from 1GB)
- **Database Pool**: 2-10 connections (reduced)
- **Features**: Git-like versioning, Iceberg catalog
- **Optimizations**: Minimal logging, reduced connection pool

### PostgreSQL (Metadata Store)
- **Storage**: 5Gi (minimal for POC)
- **Memory**: 128Mi-256Mi
- **CPU**: 100m-500m
- **Connections**: 50 max (reduced from 100)
- **Shared Buffers**: 128MB (reduced from 256MB)
- **Optimizations**: Reduced buffer sizes, minimal connections

## 🔗 Access Information

| Service | URL | Credentials |
|---------|-----|-------------|
| **MinIO Console** | http://localhost:30901 | admin / TaxBridge2025!MinIO |
| **MinIO API** | http://localhost:30900 | admin / TaxBridge2025!MinIO |
| **Nessie API** | http://localhost:30192/api/v2 | No auth |
| **Warehouse** | s3://tax-bridge/warehouse | - |

## ✅ What's Included (Minimal)

- ✅ MinIO single-node deployment
- ✅ Nessie catalog with JDBC backend
- ✅ PostgreSQL for Nessie metadata
- ✅ Automatic bucket creation (tax-bridge)
- ✅ Warehouse location configured
- ✅ Health checks
- ✅ NodePort services for easy access

## ❌ What's NOT Included (For POC)

- ❌ High Availability (single replicas)
- ❌ Distributed MinIO
- ❌ Authentication/Authorization
- ❌ TLS/SSL
- ❌ Prometheus metrics
- ❌ Advanced monitoring
- ❌ Resource-intensive optimizations
- ❌ Backup automation

## 🧪 Testing the POC

### 1. Verify Deployment
```bash
kubectl get pods -n minio-tenant
kubectl get pods -n nessie
```

Expected output: All pods in "Running" state

### 2. Test MinIO
```bash
# Open console
open http://localhost:30901

# Test API
curl http://localhost:30900/minio/health/live
```

### 3. Test Nessie
```bash
# Get configuration
curl http://localhost:30192/api/v2/config | jq

# List references
curl http://localhost:30192/api/v2/trees | jq
```

### 4. Create Test Data

```bash
# Create a dev branch
curl -X POST http://localhost:30192/api/v2/trees/branch/dev \
  -H "Content-Type: application/json" \
  -d '{"name":"dev","reference":"main"}' | jq
```

## 📈 When to Scale Up

This POC configuration is suitable for:
- ✅ Testing functionality
- ✅ Learning the platform
- ✅ Small datasets (< 10GB)
- ✅ Development and testing
- ✅ Demo to stakeholders

**NOT suitable for:**
- ❌ Production workloads
- ❌ Large datasets (> 50GB)
- ❌ Multiple concurrent users
- ❌ High throughput requirements
- ❌ Long-term data storage

## 🚀 Migration Path to Data Center

Once POC is validated, scale up for data center:

### 1. Storage
```yaml
# POC
storage: 10Gi (MinIO), 5Gi (PostgreSQL)

# Data Center
storage: 1Ti+ per MinIO node, 50Gi+ PostgreSQL
storageClassName: ceph-rbd  # or your storage class
```

### 2. Resources
```yaml
# POC
memory: 640Mi total
cpu: 400m total

# Data Center
memory: 16Gi+ per node
cpu: 4+ cores per node
```

### 3. High Availability
```yaml
# POC
replicas: 1 (all components)

# Data Center
MinIO: 4+ nodes (distributed)
Nessie: 2-3 replicas
PostgreSQL: HA with replication
```

### 4. Security
```yaml
# POC
authentication: disabled
tls: disabled
secrets: in-cluster

# Data Center
authentication: OIDC/OAuth
tls: enabled
secrets: external (Vault)
network-policies: enabled
```

### 5. Additional Components
```yaml
# Data Center adds:
- Load balancer (MetalLB)
- Ingress controller
- Prometheus + Grafana
- Backup automation
- Log aggregation
```

## 🔍 Monitoring POC

### Check Resource Usage
```bash
# Pod resource usage
kubectl top pods -n minio-tenant
kubectl top pods -n nessie

# Node resource usage
kubectl top nodes
```

### Check Logs
```bash
# MinIO
kubectl logs -n minio-tenant -l app=minio --tail=50

# Nessie
kubectl logs -n nessie -l app=nessie --tail=50

# PostgreSQL
kubectl logs -n nessie -l app=postgres --tail=50
```

## 💡 POC Tips

1. **Keep it Simple**: This minimal config is intentional - add complexity only when needed
2. **Monitor Resources**: Use `kubectl top` to watch resource usage
3. **Test Small**: Start with small datasets to validate functionality
4. **Document Issues**: Note any issues for data center planning
5. **Measure Performance**: Baseline performance metrics for comparison
6. **Test Workflows**: Validate your intended data workflows
7. **Clean Up**: Use `./kubernetes/cleanup.sh` when done testing

## 🐛 Common POC Issues

### Out of Memory
```bash
# If pods are OOMKilled, slightly increase limits:
# Edit deployment and increase memory limits by 128Mi increments
```

### Slow Performance
```bash
# Expected - this is minimal config
# Document bottlenecks for data center planning
```

### Storage Full
```bash
# Clean up test data
# Or increase PVC size (requires recreation)
```

## 📚 Reference Configurations

Your existing working configurations are preserved in:
- `kubernetes/base/` - Base configurations
- `kubernetes/overlays/` - Environment-specific overlays

These are **not modified** and available for reference if you encounter issues.

## ✅ Success Criteria for POC

- [ ] All pods running and healthy
- [ ] MinIO console accessible
- [ ] Can create/read/write to S3 bucket
- [ ] Nessie API responding
- [ ] Can create branches in Nessie
- [ ] Can connect Spark/Trino (next phase)
- [ ] Resource usage < 2GB RAM
- [ ] Storage usage < 15GB

Once all criteria are met, you're ready to plan the data center deployment! 🎉

## 🔄 Cleanup

```bash
./kubernetes/cleanup.sh
```

This will remove all resources and free up your disk space.

---

**Remember**: This is a POC setup optimized for your Mac M4. The data center deployment will be significantly more robust with HA, security, monitoring, and proper resource allocation.
