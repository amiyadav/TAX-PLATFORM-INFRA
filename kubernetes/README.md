# Tax Platform Infrastructure - Kubernetes

This directory contains Kubernetes manifests for the tax platform infrastructure components.

## Structure

```
kubernetes/
├── namespaces/          # Namespace definitions
├── minio/              # MinIO object storage (using MinIO Operator)
└── nessie/             # Nessie catalog service (using Helm-based approach)
```

## Architecture Decisions (from setup.txt)

### MinIO
- **Pattern**: MinIO Operator (K8s-native tenant/operator)
- **Why**: Operator manages distributed setup, drives, users, TLS, scaling, and best practices
- **Storage**: Using local PVs/block devices for predictable performance

### Nessie
- **Pattern**: Helm-based deployment
- **Why**: Lightweight service; Helm + PostgreSQL + ingress works well
- **Backend**: PostgreSQL for metadata storage

## Deployment Order

1. Create namespaces
2. Deploy MinIO Operator and create MinIO tenant
3. Deploy PostgreSQL for Nessie
4. Deploy Nessie service

## Prerequisites

- Kubernetes cluster running (Docker Desktop Kubernetes or Minikube)
- kubectl configured
- Helm 3.x installed (for deploying operators and services)

## Quick Start

```bash
# Apply namespaces
kubectl apply -f namespaces/

# Deploy MinIO Operator
kubectl apply -f minio/

# Deploy Nessie (with PostgreSQL)
kubectl apply -f nessie/
```

## Accessing Services

### MinIO
- Console: http://localhost:9001
- API: http://localhost:9000

### Nessie
- API: http://localhost:19120/api/v2
- UI: http://localhost:19120

## Notes

- This infrastructure uses the same images as the existing setup in `/Users/amit/Documents/git/tax-platform/infrastructure/kubernetes/base`
- All resources are designed to work with Docker Desktop Kubernetes on M1 Mac
