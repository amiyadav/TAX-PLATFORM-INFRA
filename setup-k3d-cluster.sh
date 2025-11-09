#!/bin/bash
set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}K3d Cluster Setup for Tax Bridge${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Check if k3d is installed
if ! command -v k3d &> /dev/null; then
    echo -e "${YELLOW}k3d not found. Installing...${NC}"
    brew install k3d
    echo -e "${GREEN}✓ k3d installed${NC}"
else
    echo -e "${GREEN}✓ k3d already installed${NC}"
fi

echo ""

# Check if cluster already exists
if k3d cluster list | grep -q "tax-bridge"; then
    echo -e "${YELLOW}Cluster 'tax-bridge' already exists.${NC}"
    read -p "Do you want to delete and recreate it? (yes/no): " recreate
    if [ "$recreate" = "yes" ]; then
        echo -e "${YELLOW}Deleting existing cluster...${NC}"
        k3d cluster delete tax-bridge
        echo -e "${GREEN}✓ Cluster deleted${NC}"
    else
        echo -e "${YELLOW}Using existing cluster${NC}"
        exit 0
    fi
fi

echo ""
echo -e "${BLUE}Creating k3d cluster...${NC}"
echo ""

# Create k3d cluster with proper port mappings
k3d cluster create tax-bridge \
  --api-port 6550 \
  --servers 1 \
  --agents 2 \
  --port "30900:30900@loadbalancer" \
  --port "30901:30901@loadbalancer" \
  --port "30192:30192@loadbalancer" \
  --port "30180:30180@loadbalancer" \
  --port "30810:30810@loadbalancer" \
  --volume /tmp/k3d-tax-bridge:/tmp/storage@all \
  --wait

echo ""
echo -e "${GREEN}✓ K3d cluster created successfully!${NC}"
echo ""

# Verify cluster
echo -e "${BLUE}Verifying cluster...${NC}"
kubectl cluster-info
echo ""

kubectl get nodes
echo ""

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Cluster Ready!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo "1. Deploy infrastructure: ./kubernetes/deploy.sh"
echo "2. Access services on localhost:"
echo "   - MinIO Console: http://localhost:30901"
echo "   - MinIO API: http://localhost:30900"
echo "   - Nessie API: http://localhost:30192"
echo "   - Trino Web UI: http://localhost:30180/ui"
echo "   - Flink Web UI: http://localhost:30810"
echo ""
echo -e "${YELLOW}Cluster management:${NC}"
echo "  Stop:    k3d cluster stop tax-bridge"
echo "  Start:   k3d cluster start tax-bridge"
echo "  Delete:  k3d cluster delete tax-bridge"
echo ""
