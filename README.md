# Tax Bridge Infrastructure - README

## Overview

This repository contains production-ready Kubernetes manifests for the Tax Bridge data platform infrastructure. The setup is designed to work seamlessly on local development machines (Mac M1/M4) and can be scaled to on-premise datacenter deployments.

## 📚 Documentation Quick Links

### Getting Started
- **[Quick Start Guide](QUICKSTART.md)** - Get up and running in 10 minutes
- **[POC Setup Guide](POC-SETUP.md)** - Proof of concept deployment
- **[Kubernetes Setup Guide](KUBERNETES-SETUP-GUIDE.md)** - Detailed K8s configuration

### Learning & Tutorials
- **[Nessie + Iceberg Tutorial](NESSIE-ICEBERG-TUTORIAL.md)** - Comprehensive learning guide
- **[Nessie Branching Practical Guide](NESSIE-BRANCHING-PRACTICAL-GUIDE.md)** - Hands-on branching and time-travel
- **[Time-Travel Demo Results](TIME-TRAVEL-DEMO-RESULTS.md)** - Executed demo with analysis
- **[Trino Web UI Guide](TRINO-WEB-UI-GUIDE.md)** - Using the Trino query interface

### Advanced Configuration
- **[Trino Multi-Catalog Setup](TRINO-MULTI-CATALOG-SETUP.md)** - Query multiple branches simultaneously
- **[Implementation Summary](IMPLEMENTATION-SUMMARY.md)** - Complete feature implementation overview

### Demo Scripts
- **[demo-nessie-time-travel.sh](demo-nessie-time-travel.sh)** - Interactive time-travel demonstration

### Deployment Status
- **[Deployment Ready](DEPLOYMENT-READY.md)** - Pre-deployment checklist
- **[Deployment Status](DEPLOYMENT-STATUS.md)** - Current deployment state
- **[Deployment Success](DEPLOYMENT-SUCCESS.md)** - Post-deployment verification

## Architecture

The infrastructure consists of the following components:

### Core Components

1. **MinIO** - S3-compatible object storage
   - Namespace: `minio-tenant`
   - API Port: 30900 (NodePort)
   - Console Port: 30901 (NodePort)
   - Storage: 50Gi (configurable)
   - Bucket: `tax-bridge`
   - Warehouse Location: `s3://tax-bridge/warehouse`

2. **Nessie** - Data catalog and table versioning
   - Namespace: `nessie`
   - API Port: 30192 (NodePort)
   - Version Store: JDBC (PostgreSQL)
   - Catalog Warehouse: `s3://tax-bridge/warehouse`

3. **PostgreSQL** - Nessie metadata store
   - Namespace: `nessie`
   - Port: 5432 (ClusterIP - internal only)
   - Storage: 20Gi (configurable)
   - Database: `nessie`

## Directory Structure

```
tax-platform-infra/
├── kubernetes/
│   ├── deploy.sh              # Main deployment script
│   ├── cleanup.sh             # Cleanup script
│   ├── README.md              # This file
│   ├── namespaces/            # Kubernetes namespace definitions
│   │   ├── minio-namespace.yaml
│   │   └── nessie-namespace.yaml
│   ├── minio/                 # MinIO object storage
│   │   ├── README.md
│   │   ├── minio-deployment.yaml
│   │   ├── minio-init-job.yaml
│   │   └── operator-install.yaml (future)
│   └── nessie/                # Nessie catalog
│       ├── README.md
│       ├── nessie-configmap.yaml
│       ├── nessie-deployment.yaml
│       └── postgres-deployment.yaml
└── setup.txt                  # Architecture guidelines
```

## Prerequisites

### Local Development (Mac M1/M4)

1. **Docker Desktop**
   - Install Docker Desktop for Mac
   - Enable Kubernetes in Docker Desktop settings
   - Allocate sufficient resources:
     - CPU: 4+ cores
     - Memory: 8+ GB
     - Disk: 50+ GB

2. **kubectl**
   ```bash
   brew install kubectl
   ```

3. **Verify Kubernetes is running**
   ```bash
   kubectl cluster-info
   kubectl get nodes
   ```

### On-Premise Datacenter

For production deployment in on-premise datacenter, you'll need:

1. Kubernetes cluster (v1.24+)
2. Storage provisioner (e.g., Ceph, NFS, local-path)
3. Load balancer (e.g., MetalLB) - optional but recommended
4. Ingress controller (e.g., NGINX, Traefik) - optional

## Quick Start

### 1. Clone the Repository

```bash
cd /Users/amit/Documents/git/tax-platform-infra
```

### 2. Deploy Infrastructure

```bash
./kubernetes/deploy.sh
```

This script will:
- Create namespaces
- Deploy MinIO with object storage
- Initialize MinIO buckets (`tax-bridge`)
- Deploy PostgreSQL for Nessie
- Deploy Nessie catalog service
- Display access information

### 3. Verify Deployment

```bash
# Check all pods are running
kubectl get pods -n minio-tenant
kubectl get pods -n nessie

# Check services
kubectl get svc -n minio-tenant
kubectl get svc -n nessie
```

### 4. Access Services

#### MinIO Console
- URL: http://localhost:30901
- Username: `admin`
- Password: `TaxBridge2025!MinIO`

#### MinIO API (S3)
- Endpoint: http://localhost:30900
- Access Key: `admin`
- Secret Key: `TaxBridge2025!MinIO`
- Bucket: `tax-bridge`
- Warehouse: `s3://tax-bridge/warehouse`

#### Nessie Catalog
- API URL: http://localhost:30192/api/v2
- UI URL: http://localhost:30192

## Configuration

### Environment-Specific Configuration

#### Local Development
- Uses `hostpath` storage class (Docker Desktop)
- NodePort services for easy access
- Single replicas for all components
- Moderate resource limits

#### Production (On-Premise)
- Change storage class to your datacenter storage (e.g., `ceph-rbd`, `nfs`)
- Use LoadBalancer service type (requires MetalLB or similar)
- Scale replicas for high availability (MinIO: 4+ nodes, Nessie: 2+ replicas)
- Increase resource limits based on workload
- Enable authentication and TLS
- Implement proper secret management (HashiCorp Vault, external secrets)

### Warehouse Location

The default warehouse location is configured as:
```
s3://tax-bridge/warehouse
```

This is configured in:
- Nessie ConfigMap: `kubernetes/nessie/nessie-configmap.yaml`
- MinIO bucket initialization: `kubernetes/minio/minio-init-job.yaml`

### Secrets Management

**Local Development**: Secrets are stored in Kubernetes Secret resources (not secure for production)

**Production**: Replace with external secrets management:
- HashiCorp Vault
- AWS Secrets Manager
- Azure Key Vault
- External Secrets Operator

### Storage Configuration

#### Local (Docker Desktop)
```yaml
storageClassName: hostpath
```

#### Production Examples

**Ceph RBD:**
```yaml
storageClassName: ceph-rbd
```

**NFS:**
```yaml
storageClassName: nfs-client
```

**Local Path (for dedicated storage nodes):**
```yaml
storageClassName: local-path
```

## Scaling for Production

### MinIO High Availability

For production, consider using MinIO Operator for distributed setup:

```bash
# Install MinIO Operator (future enhancement)
kubectl apply -f kubernetes/minio/operator-install.yaml
```

Configure distributed MinIO with 4+ nodes for erasure coding and high availability.

### Nessie High Availability

Update `kubernetes/nessie/nessie-deployment.yaml`:

```yaml
spec:
  replicas: 3  # Increase from 1 to 3
```

### PostgreSQL High Availability

For production, consider:
- PostgreSQL Operator (e.g., Zalando Postgres Operator, Crunchy Data)
- Managed PostgreSQL service
- PostgreSQL with replication (primary + replicas)

## Monitoring and Observability

### Recommended Stack (Future)
- Prometheus for metrics
- Grafana for visualization
- Loki for log aggregation
- Alertmanager for alerting

### Check Logs

```bash
# MinIO logs
kubectl logs -n minio-tenant -l app=minio -f

# Nessie logs
kubectl logs -n nessie -l app=nessie -f

# PostgreSQL logs
kubectl logs -n nessie -l app=postgres -f
```

## Testing

### Test MinIO

```bash
# Open MinIO console
open http://localhost:30901

# Or use AWS CLI
aws --endpoint-url http://localhost:30900 \
    --access-key admin \
    --secret-key TaxBridge2025!MinIO \
    s3 ls s3://tax-bridge/
```

### Test Nessie

```bash
# Get configuration
curl http://localhost:30192/api/v2/config | jq

# List branches
curl http://localhost:30192/api/v2/trees | jq

# Create a branch
curl -X POST http://localhost:30192/api/v2/trees/branch/dev \
  -H "Content-Type: application/json" \
  -d '{"name":"dev","hash":"main"}' | jq
```

## Troubleshooting

### Pods Not Starting

```bash
# Check pod status
kubectl get pods -n minio-tenant
kubectl get pods -n nessie

# Describe pod for details
kubectl describe pod <pod-name> -n <namespace>

# Check events
kubectl get events -n <namespace> --sort-by='.lastTimestamp'
```

### MinIO Not Accessible

```bash
# Check MinIO service
kubectl get svc -n minio-tenant

# Check MinIO logs
kubectl logs -n minio-tenant -l app=minio -f

# Port-forward if NodePort not working
kubectl port-forward -n minio-tenant svc/minio 9000:9000
kubectl port-forward -n minio-tenant svc/minio-console 9001:9001
```

### Nessie Connection Issues

```bash
# Check Nessie logs
kubectl logs -n nessie -l app=nessie -f

# Check PostgreSQL connectivity
kubectl exec -it -n nessie <nessie-pod-name> -- \
  curl -v postgres:5432

# Check PostgreSQL logs
kubectl logs -n nessie -l app=postgres -f
```

### Storage Issues

```bash
# Check PVCs
kubectl get pvc -n minio-tenant
kubectl get pvc -n nessie

# Check PV
kubectl get pv

# Describe PVC for details
kubectl describe pvc <pvc-name> -n <namespace>
```

## Cleanup

To remove all infrastructure components:

```bash
./kubernetes/cleanup.sh
```

This will prompt you to:
1. Delete all deployments and services
2. Delete persistent volume claims (data deletion)
3. Delete namespaces

## Migration to Production

When migrating to on-premise datacenter:

1. **Update Storage Classes**
   - Replace `hostpath` with your datacenter storage class
   - Example: `ceph-rbd`, `nfs-client`, `local-path`

2. **Update Service Types**
   - Change `NodePort` to `LoadBalancer` (requires MetalLB or similar)
   - Or configure Ingress resources

3. **Scale Resources**
   - Increase replicas for HA
   - Increase resource limits
   - Increase storage sizes

4. **Enable Security**
   - Enable Nessie authentication
   - Enable TLS/SSL
   - Implement proper secret management
   - Configure network policies
   - Enable RBAC

5. **Add Monitoring**
   - Deploy Prometheus Operator
   - Configure Grafana dashboards
   - Set up alerting

6. **Backup Strategy**
   - Configure MinIO bucket replication
   - Backup PostgreSQL database
   - Regular snapshot of PVs

## Support and Documentation

- MinIO Documentation: https://min.io/docs/
- Nessie Documentation: https://projectnessie.org/
- Kubernetes Documentation: https://kubernetes.io/docs/

## Next Steps

1. Deploy Trino for SQL query engine
2. Deploy Apache Flink for stream processing
3. Deploy Apache Airflow for orchestration
4. Deploy OpenMetadata for data discovery
5. Implement monitoring and alerting
6. Set up CI/CD pipelines with GitOps (ArgoCD/Flux)

## License

[Your License Here]

## Contributing

[Your Contributing Guidelines Here]
