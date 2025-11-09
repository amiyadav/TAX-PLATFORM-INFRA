#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${YELLOW}========================================${NC}"
echo -e "${YELLOW}Tax Bridge Infrastructure Cleanup${NC}"
echo -e "${YELLOW}========================================${NC}"
echo ""

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    echo -e "${RED}Error: kubectl is not installed or not in PATH${NC}"
    exit 1
fi

# Check if Kubernetes cluster is running
if ! kubectl cluster-info &> /dev/null; then
    echo -e "${RED}Error: Kubernetes cluster is not running${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Kubernetes cluster is running${NC}"
echo ""

# Confirm cleanup
echo -e "${RED}⚠️  WARNING: This will delete all Tax Bridge infrastructure components!${NC}"
echo -e "${YELLOW}This includes:${NC}"
echo -e "  - Flink JobManager and TaskManagers"
echo -e "  - MinIO deployment and data"
echo -e "  - Nessie catalog and metadata"
echo -e "  - PostgreSQL database and data"
echo -e "  - Trino query engine"
echo -e "  - All persistent volumes and data"
echo ""
read -p "Are you sure you want to continue? (yes/no): " -r
echo
if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    echo -e "${GREEN}Cleanup cancelled${NC}"
    exit 0
fi

# Step 1: Delete Flink
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 1: Deleting Flink${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl delete -f kubernetes/flink/flink-taskmanager-statefulset.yaml --ignore-not-found=true 2>/dev/null || true
kubectl delete -f kubernetes/flink/flink-jobmanager-statefulset.yaml --ignore-not-found=true 2>/dev/null || true
kubectl delete -f kubernetes/flink/flink-configmap.yaml --ignore-not-found=true 2>/dev/null || true
echo -e "${GREEN}✓ Flink deleted${NC}"
echo ""

# Step 2: Delete Trino
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 2: Deleting Trino${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl delete -f kubernetes/trino/trino-statefulset.yaml --ignore-not-found=true 2>/dev/null || true
kubectl delete -f kubernetes/trino/trino-configmap.yaml --ignore-not-found=true 2>/dev/null || true
echo -e "${GREEN}✓ Trino deleted${NC}"
echo ""

# Step 3: Delete Nessie
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 3: Deleting Nessie${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl delete -f kubernetes/nessie/nessie-deployment.yaml --ignore-not-found=true 2>/dev/null || true
kubectl delete -f kubernetes/nessie/nessie-configmap.yaml --ignore-not-found=true 2>/dev/null || true
echo -e "${GREEN}✓ Nessie deleted${NC}"
echo ""

# Step 4: Delete PostgreSQL
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 4: Deleting PostgreSQL${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl delete -f kubernetes/nessie/postgres-deployment.yaml --ignore-not-found=true 2>/dev/null || true
echo -e "${GREEN}✓ PostgreSQL deleted${NC}"
echo ""

# Step 5: Delete MinIO initialization job
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 5: Deleting MinIO initialization${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl delete -f kubernetes/minio/minio-init-job.yaml --ignore-not-found=true 2>/dev/null || true
echo -e "${GREEN}✓ MinIO initialization deleted${NC}"
echo ""

# Step 6: Delete MinIO
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 6: Deleting MinIO${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl delete -f kubernetes/minio/minio-deployment.yaml --ignore-not-found=true 2>/dev/null || true
echo -e "${GREEN}✓ MinIO deleted${NC}"
echo ""

# Wait a moment for resources to be deleted
echo -e "${YELLOW}⏳ Waiting for resources to be deleted...${NC}"
sleep 5

# Step 7: Delete PVCs (this will delete all data)
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 7: Deleting Persistent Volume Claims${NC}"
echo -e "${BLUE}========================================${NC}"
echo -e "${RED}⚠️  This will permanently delete all data!${NC}"
read -p "Delete all persistent volume claims and data? (yes/no): " -r
echo
if [[ $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    kubectl delete pvc --all -n data-processing --ignore-not-found=true 2>/dev/null || true
    kubectl delete pvc --all -n data-storage --ignore-not-found=true 2>/dev/null || true
    kubectl delete pvc --all -n data-catalog --ignore-not-found=true 2>/dev/null || true
    echo -e "${GREEN}✓ Persistent Volume Claims deleted${NC}"
else
    echo -e "${YELLOW}Skipping PVC deletion (data preserved)${NC}"
fi
echo ""

# Step 7: Delete Namespaces
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 7: Deleting Namespaces${NC}"
echo -e "${BLUE}========================================${NC}"
read -p "Delete namespaces? (yes/no): " -r
echo
if [[ $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    kubectl delete -f kubernetes/namespaces/ --ignore-not-found=true 2>/dev/null || true
    echo -e "${GREEN}✓ Namespaces deleted${NC}"
else
    echo -e "${YELLOW}Namespaces preserved${NC}"
fi
echo ""

# Display final status
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Checking remaining resources${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "${YELLOW}Data Storage Namespace:${NC}"
kubectl get all -n data-storage 2>/dev/null || echo "  No resources found or namespace deleted"
echo ""
echo -e "${YELLOW}Data Catalog Namespace:${NC}"
kubectl get all -n data-catalog 2>/dev/null || echo "  No resources found or namespace deleted"
echo ""

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}✓ Cleanup Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${YELLOW}To redeploy the infrastructure:${NC}"
echo -e "  ./kubernetes/deploy.sh"
echo ""
