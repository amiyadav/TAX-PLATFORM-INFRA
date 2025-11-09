# Kubernetes Setup Guide - Local, QA, and Production

## Overview

This guide covers Kubernetes setup across all environments:
- **Local (Mac M4)**: k3d for development/POC
- **QA Environment**: k3s on Linux VMs/bare-metal
- **Production (In-House Data Center)**: k3s or kubeadm

## 🏠 Local Development (Mac M4) - Using k3d

### Option 1: K3d (Recommended)

**What is k3d?**
- K3s running in Docker containers
- Perfect for local development
- Identical to QA/Production k3s
- Works with your existing Docker Desktop

**Setup:**
```bash
# Run the setup script
./setup-k3d-cluster.sh

# Or manual setup:
brew install k3d

k3d cluster create tax-bridge \
  --api-port 6550 \
  --servers 1 \
  --agents 2 \
  --port "30900:30900@loadbalancer" \
  --port "30901:30901@loadbalancer" \
  --port "30192:30192@loadbalancer"
```

**Benefits:**
- ✅ Same as QA/Production (k3s)
- ✅ Fast startup (seconds)
- ✅ Uses Docker Desktop (already installed)
- ✅ Easy cleanup
- ✅ Multiple clusters support

**Management:**
```bash
# Start cluster
k3d cluster start tax-bridge

# Stop cluster
k3d cluster stop tax-bridge

# Delete cluster
k3d cluster delete tax-bridge

# List clusters
k3d cluster list
```

---

### Option 2: Docker Desktop Kubernetes (Current)

**Keep using if:**
- You're already familiar with it
- Just need quick POC
- Don't need QA/prod parity

**Note:** Your manifests will work on both!

---

## 🧪 QA Environment Setup (Linux Servers)

### Recommended: K3s on Linux

**Why K3s for QA?**
- ✅ Production-ready
- ✅ Lightweight (512MB RAM minimum)
- ✅ Easy to install and maintain
- ✅ Perfect for on-premise
- ✅ Automatic HA with embedded etcd

### Single-Node K3s (Quick QA)

```bash
# SSH to your QA server
ssh qa-server

# Install k3s
curl -sfL https://get.k3s.io | sh -

# Check status
sudo systemctl status k3s

# Get kubeconfig
sudo cat /etc/rancher/k3s/k3s.yaml

# Copy kubeconfig to your local machine
# Edit server URL to point to QA server IP
```

### Multi-Node K3s (HA QA)

**On first master node:**
```bash
# Install k3s in cluster mode
curl -sfL https://get.k3s.io | sh -s - server \
  --cluster-init \
  --write-kubeconfig-mode 644

# Get node token
sudo cat /var/lib/rancher/k3s/server/node-token
```

**On additional master nodes:**
```bash
# Join as server (control plane)
curl -sfL https://get.k3s.io | sh -s - server \
  --server https://<first-master-ip>:6443 \
  --token <node-token>
```

**On worker nodes:**
```bash
# Join as agent (worker)
curl -sfL https://get.k3s.io | sh -s - agent \
  --server https://<master-ip>:6443 \
  --token <node-token>
```

### K3s Configuration File

Create `/etc/rancher/k3s/config.yaml`:
```yaml
# QA Configuration
write-kubeconfig-mode: "0644"
tls-san:
  - "qa.taxbridge.local"
  - "<qa-server-ip>"
cluster-cidr: "10.42.0.0/16"
service-cidr: "10.43.0.0/16"
```

---

## 🏭 Production (In-House Data Center)

### Option 1: K3s (Recommended for Small-Medium Scale)

**Best for:**
- Up to 100 nodes
- Simpler operations
- Resource efficiency

**HA Setup (3 masters + N workers):**

**On each master node:**
```bash
# First master
curl -sfL https://get.k3s.io | sh -s - server \
  --cluster-init \
  --disable traefik \
  --disable servicelb \
  --write-kubeconfig-mode 644 \
  --tls-san=k8s.taxbridge.local

# Additional masters
curl -sfL https://get.k3s.io | sh -s - server \
  --server https://<first-master-ip>:6443 \
  --token <node-token> \
  --disable traefik \
  --disable servicelb
```

**Worker nodes:**
```bash
curl -sfL https://get.k3s.io | sh -s - agent \
  --server https://<lb-ip>:6443 \
  --token <node-token>
```

---

### Option 2: kubeadm (For Large Scale)

**Best for:**
- 100+ nodes
- Complex requirements
- Full Kubernetes features

**Setup (abbreviated):**
```bash
# On all nodes - install container runtime
sudo apt-get update
sudo apt-get install -y containerd

# Install kubeadm, kubelet, kubectl
sudo apt-get install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl

# On master node
sudo kubeadm init --pod-network-cidr=10.244.0.0/16

# On worker nodes
sudo kubeadm join <master-ip>:6443 --token <token> --discovery-token-ca-cert-hash sha256:<hash>
```

---

## 📦 Storage Configuration

### Local/QA: local-path provisioner (included in k3s)

```yaml
storageClassName: local-path  # Default in k3s
```

### Production Options:

**1. Ceph (Recommended for on-premise)**
```bash
# Install Rook-Ceph operator
kubectl apply -f https://raw.githubusercontent.com/rook/rook/release-1.12/deploy/examples/crds.yaml
kubectl apply -f https://raw.githubusercontent.com/rook/rook/release-1.12/deploy/examples/operator.yaml
```

```yaml
storageClassName: rook-ceph-block
```

**2. NFS**
```bash
# Install NFS provisioner
helm repo add nfs-subdir-external-provisioner \
  https://kubernetes-sigs.github.io/nfs-subdir-external-provisioner
helm install nfs-provisioner nfs-subdir-external-provisioner/nfs-subdir-external-provisioner \
  --set nfs.server=nfs-server.local \
  --set nfs.path=/export
```

```yaml
storageClassName: nfs-client
```

**3. Local Path (for dedicated storage nodes)**
```yaml
storageClassName: local-path
```

---

## 🌐 Networking

### Load Balancer Options

**Local (k3d):**
- Built-in LoadBalancer support
- Port forwarding automatically configured

**QA/Production with K3s:**

**Option 1: MetalLB (Recommended)**
```bash
kubectl apply -f https://raw.githubusercontent.com/metallb/metallb/v0.13.12/config/manifests/metallb-native.yaml

# Configure IP pool
cat <<EOF | kubectl apply -f -
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: production-pool
  namespace: metallb-system
spec:
  addresses:
  - 192.168.1.240-192.168.1.250
EOF
```

**Option 2: NodePort (Simple)**
- Keep using NodePort (as configured)
- Access via node IP + NodePort

---

## 🔄 Migration Path

### 1. Local (Mac) → QA

```bash
# Export manifests (they work as-is!)
# Just update storageClassName if needed

# Deploy to QA
kubectl apply -f kubernetes/namespaces/
kubectl apply -f kubernetes/minio/
kubectl apply -f kubernetes/nessie/
```

### 2. QA → Production

**Update only:**
```yaml
# In deployments:
replicas: 3  # Increase replicas
storageClassName: rook-ceph-block  # Use production storage

# Services:
type: LoadBalancer  # If using MetalLB
```

---

## 📋 Environment Comparison

| Feature | Local (k3d) | QA (k3s) | Production |
|---------|-------------|----------|------------|
| **Setup Time** | 2 minutes | 10 minutes | 1 hour |
| **Nodes** | 3 (containers) | 1-3 VMs | 5+ bare-metal |
| **HA** | No | Optional | Yes |
| **Storage** | local-path | local-path/NFS | Ceph/SAN |
| **LoadBalancer** | Built-in | MetalLB | MetalLB/Hardware |
| **Monitoring** | Basic | Basic | Full stack |
| **Backup** | None | Manual | Automated |

---

## 🚀 Quick Start Commands

### For Local Development (k3d):
```bash
./setup-k3d-cluster.sh
./kubernetes/deploy.sh
```

### For QA (k3s):
```bash
# On QA server
curl -sfL https://get.k3s.io | sh -

# Copy kubeconfig to local machine
scp qa-server:/etc/rancher/k3s/k3s.yaml ~/.kube/qa-config
export KUBECONFIG=~/.kube/qa-config

# Deploy
./kubernetes/deploy.sh
```

### For Production:
```bash
# Use production runbook (create separately)
# Set up HA control plane
# Configure storage
# Set up monitoring
# Deploy with GitOps (ArgoCD)
```

---

## 🎯 Recommendation for Your Use Case

```
Local (Mac M4)  →  QA  →  Production
     k3d       →  k3s  →    k3s
```

**Why this path?**
1. **Same technology** across all environments
2. **Your manifests work everywhere** (minimal changes)
3. **Learn once, use everywhere**
4. **Resource efficient** for your Mac
5. **Production-proven** (used by enterprises)

---

## 📝 Next Steps

1. **Now**: Use k3d on Mac (run `./setup-k3d-cluster.sh`)
2. **This Week**: Set up k3s on QA server
3. **Next Phase**: Plan production k3s cluster
4. **Future**: Add GitOps (ArgoCD) for deployments

---

## 🔗 Resources

- K3s Documentation: https://docs.k3s.io/
- K3d Documentation: https://k3d.io/
- MetalLB: https://metallb.universe.tf/
- Rook-Ceph: https://rook.io/
- Kubeadm: https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/
