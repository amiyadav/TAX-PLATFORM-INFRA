#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Tax Bridge Infrastructure Deployment${NC}"
echo -e "${GREEN}Environment: Local Development${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    echo -e "${RED}Error: kubectl is not installed or not in PATH${NC}"
    exit 1
fi

# Check if Kubernetes cluster is running
if ! kubectl cluster-info &> /dev/null; then
    echo -e "${RED}Error: Kubernetes cluster is not running${NC}"
    echo -e "${YELLOW}Please start Docker Desktop Kubernetes or your local cluster${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Kubernetes cluster is running${NC}"
echo ""

# Function to wait for deployment to be ready
wait_for_deployment() {
    local namespace=$1
    local deployment=$2
    local timeout=300

    echo -e "${YELLOW}⏳ Waiting for deployment/$deployment in namespace $namespace to be ready...${NC}"
    kubectl wait --for=condition=available --timeout=${timeout}s \
        deployment/$deployment -n $namespace 2>/dev/null || {
        echo -e "${RED}Warning: Deployment $deployment might not be ready yet${NC}"
        return 1
    }
    echo -e "${GREEN}✓ Deployment $deployment is ready${NC}"
}

# Function to wait for job completion
wait_for_job() {
    local namespace=$1
    local job=$2
    local timeout=300

    echo -e "${YELLOW}⏳ Waiting for job/$job in namespace $namespace to complete...${NC}"
    kubectl wait --for=condition=complete --timeout=${timeout}s \
        job/$job -n $namespace 2>/dev/null || {
        echo -e "${RED}Warning: Job $job might not have completed successfully${NC}"
        echo -e "${YELLOW}Checking job logs:${NC}"
        kubectl logs job/$job -n $namespace 2>/dev/null || true
        return 1
    }
    echo -e "${GREEN}✓ Job $job completed successfully${NC}"
}

# Function to wait for statefulset to be ready
wait_for_statefulset() {
    local namespace=$1
    local statefulset=$2
    local timeout=300

    echo -e "${YELLOW}⏳ Waiting for statefulset/$statefulset in namespace $namespace to be ready...${NC}"
    kubectl wait --for=jsonpath='{.status.readyReplicas}'=1 --timeout=${timeout}s \
        statefulset/$statefulset -n $namespace 2>/dev/null || {
        echo -e "${RED}Warning: StatefulSet $statefulset might not be ready yet${NC}"
        return 1
    }
    echo -e "${GREEN}✓ StatefulSet $statefulset is ready${NC}"
}

# Step 1: Create Namespaces
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 1: Creating namespaces${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl apply -f kubernetes/namespaces/
echo -e "${GREEN}✓ Namespaces created${NC}"
echo ""

# Step 2: Deploy MinIO
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 2: Deploying MinIO${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl apply -f kubernetes/minio/minio-deployment.yaml
echo -e "${GREEN}✓ MinIO deployment applied${NC}"
echo ""

# Wait for MinIO to be ready
wait_for_deployment "data-storage" "minio"
sleep 10  # Give MinIO a bit more time to fully initialize
echo ""

# Step 3: Initialize MinIO (create buckets)
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 3: Initializing MinIO buckets${NC}"
echo -e "${BLUE}========================================${NC}"
# Delete old job if exists
kubectl delete job minio-init -n data-storage --ignore-not-found=true 2>/dev/null || true
sleep 2
kubectl apply -f kubernetes/minio/minio-init-job.yaml
echo -e "${GREEN}✓ MinIO initialization job created${NC}"
echo ""

# Wait for MinIO init job
wait_for_job "data-storage" "minio-init"
echo ""

# Step 4: Deploy PostgreSQL for Nessie
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 4: Deploying PostgreSQL (StatefulSet)${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl apply -f kubernetes/nessie/postgres-deployment.yaml
echo -e "${GREEN}✓ PostgreSQL StatefulSet applied${NC}"
echo ""

# Wait for PostgreSQL StatefulSet to be ready
wait_for_statefulset "data-catalog" "postgres"
sleep 5  # Give PostgreSQL time to accept connections
echo ""

# Step 5: Deploy Nessie ConfigMap
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 5: Deploying Nessie ConfigMap${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl apply -f kubernetes/nessie/nessie-configmap.yaml
echo -e "${GREEN}✓ Nessie ConfigMap applied${NC}"
echo ""

# Step 6: Deploy Nessie
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 6: Deploying Nessie Catalog${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl apply -f kubernetes/nessie/nessie-deployment.yaml
echo -e "${GREEN}✓ Nessie deployment applied${NC}"
echo ""

# Wait for Nessie to be ready
wait_for_deployment "data-catalog" "nessie"
echo ""

# Step 7: Deploy Trino Query Engine
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 7: Deploying Trino Query Engine${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl apply -f kubernetes/trino/trino-configmap.yaml
echo -e "${GREEN}✓ Trino ConfigMaps applied${NC}"
kubectl apply -f kubernetes/trino/trino-statefulset.yaml
echo -e "${GREEN}✓ Trino StatefulSet applied${NC}"
echo ""

# Wait for Trino StatefulSet to be ready
wait_for_statefulset "data-catalog" "trino"
echo ""

# Step 7: Deploy Flink
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Step 7: Deploying Flink${NC}"
echo -e "${BLUE}========================================${NC}"
kubectl apply -f kubernetes/flink/flink-configmap.yaml
kubectl apply -f kubernetes/flink/flink-jobmanager-statefulset.yaml
echo -e "${GREEN}✓ Flink JobManager deployment applied${NC}"
echo ""

# Wait for JobManager to be ready
wait_for_statefulset "data-processing" "flink-jobmanager"
sleep 10  # Give JobManager time to register
echo ""

# Deploy TaskManagers
kubectl apply -f kubernetes/flink/flink-taskmanager-statefulset.yaml
echo -e "${GREEN}✓ Flink TaskManager deployment applied${NC}"
echo ""

# Wait for TaskManagers to be ready
wait_for_statefulset "data-processing" "flink-taskmanager"
echo ""

# Display deployment status
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Deployment Status${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "${YELLOW}Data Storage Namespace:${NC}"
kubectl get pods -n data-storage
echo ""
echo -e "${YELLOW}Data Catalog Namespace:${NC}"
kubectl get pods -n data-catalog
echo ""
echo -e "${YELLOW}Data Processing Namespace:${NC}"
kubectl get pods -n data-processing
echo ""

# Display access information
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}🎉 Deployment Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${YELLOW}📝 Access Information:${NC}"
echo ""
echo -e "${GREEN}MinIO Console:${NC}"
echo -e "  🌐 URL: ${BLUE}http://localhost:30901${NC}"
echo -e "  👤 Username: ${BLUE}admin${NC}"
echo -e "  🔑 Password: ${BLUE}TaxBridge2025!MinIO${NC}"
echo ""
echo -e "${GREEN}MinIO API (S3):${NC}"
echo -e "  🌐 Endpoint: ${BLUE}http://localhost:30900${NC}"
echo -e "  🔑 Access Key: ${BLUE}admin${NC}"
echo -e "  🔑 Secret Key: ${BLUE}TaxBridge2025!MinIO${NC}"
echo -e "  🪣 Bucket: ${BLUE}tax-bridge${NC}"
echo -e "  📁 Warehouse: ${BLUE}s3://tax-bridge/warehouse${NC}"
echo ""
echo -e "${GREEN}Nessie Catalog:${NC}"
echo -e "  🌐 API URL: ${BLUE}http://localhost:30192/api/v2${NC}"
echo -e "  🌐 UI URL: ${BLUE}http://localhost:30192${NC}"
echo -e "  📊 Warehouse Location: ${BLUE}s3://tax-bridge/warehouse${NC}"
echo ""
echo -e "${GREEN}Trino Query Engine:${NC}"
echo -e "  🌐 Web UI: ${BLUE}http://localhost:30180${NC}"
echo -e "  🌐 API URL: ${BLUE}http://localhost:30180/v1/info${NC}"
echo -e "  💬 CLI: ${BLUE}kubectl exec -it trino-0 -n data-catalog -- trino${NC}"
echo ""
echo -e "${GREEN}Flink Stream Processing:${NC}"
echo -e "  🌐 Web UI: ${BLUE}http://localhost:30810${NC}"
echo -e "  📊 JobManager: ${BLUE}flink-jobmanager.data-processing:8081${NC}"
echo -e "  📦 Task Slots: ${BLUE}8 slots (2 TaskManagers × 4 slots)${NC}"
echo -e "  💾 Checkpoints: ${BLUE}s3://tax-bridge/flink-checkpoints${NC}"
echo -e "  💾 Savepoints: ${BLUE}s3://tax-bridge/flink-savepoints${NC}"
echo ""
echo -e "${GREEN}PostgreSQL (Internal):${NC}"
echo -e "  🌐 Host: ${BLUE}postgres-0.postgres.data-catalog.svc.cluster.local:5432${NC}"
echo -e "  🗄️  Database: ${BLUE}nessie${NC}"
echo -e "  👤 Username: ${BLUE}nessie${NC}"
echo ""
echo -e "${YELLOW}========================================${NC}"
echo -e "${YELLOW}📋 Useful Commands:${NC}"
echo -e "${YELLOW}========================================${NC}"
echo ""
echo -e "${YELLOW}Verify deployments:${NC}"
echo -e "  kubectl get pods -n data-storage"
echo -e "  kubectl get pods -n data-catalog"
echo -e "  kubectl get pods -n data-processing"
echo -e "  kubectl get svc -n data-storage"
echo -e "  kubectl get svc -n data-catalog"
echo -e "  kubectl get svc -n data-processing"
echo ""
echo -e "${YELLOW}View logs:${NC}"
echo -e "  kubectl logs -n data-storage -l app=minio -f"
echo -e "  kubectl logs -n data-catalog -l app=nessie -f"
echo -e "  kubectl logs -n data-catalog -l app=postgres -f"
echo -e "  kubectl logs -n data-catalog -l app=trino -f"
echo -e "  kubectl logs -n data-processing -l component=jobmanager -f"
echo -e "  kubectl logs -n data-processing -l component=taskmanager -f"
echo ""
echo -e "${YELLOW}Test MinIO:${NC}"
echo -e "  # Open MinIO console in browser"
echo -e "  open http://localhost:30901"
echo ""
echo -e "${YELLOW}Test Nessie:${NC}"
echo -e "  # Get Nessie configuration"
echo -e "  curl http://localhost:30192/api/v2/config | jq"
echo -e "  # List branches"
echo -e "  curl http://localhost:30192/api/v2/trees | jq"
echo ""
echo -e "${YELLOW}Test Trino:${NC}"
echo -e "  # Access Trino CLI inside pod"
echo -e "  kubectl exec -it -n data-catalog trino-0 -- trino"
echo -e "  # Or use local Trino CLI"
echo -e "  trino --server localhost:30180 --catalog nessie --schema db"
echo ""
echo -e "${YELLOW}Test Flink:${NC}"
echo -e "  # Open Flink Web UI in browser"
echo -e "  open http://localhost:30810"
echo -e "  # List running jobs"
echo -e "  kubectl exec -it -n data-processing flink-jobmanager-0 -- /opt/flink/bin/flink list"
echo -e "  # Submit a job"
echo -e "  kubectl exec -it -n data-processing flink-jobmanager-0 -- /opt/flink/bin/flink run examples/streaming/WordCount.jar"
echo ""
echo -e "${YELLOW}Clean up:${NC}"
echo -e "  ./kubernetes/cleanup.sh"
echo ""
echo -e "${GREEN}========================================${NC}"
