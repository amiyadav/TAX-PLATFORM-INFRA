#!/bin/bash
# Quick test script to verify S3/MinIO connectivity from Flink pod

echo "=== Testing MinIO S3 Connection ==="

# Test 1: Check MinIO health
echo "1. Testing MinIO health endpoint..."
curl -s http://minio.data-storage:9000/minio/health/live && echo "✅ MinIO is alive" || echo "❌ MinIO unreachable"

# Test 2: Test S3 list buckets with credentials
echo -e "\n2. Testing S3 API with credentials..."
curl -s -X GET \
  -H "Host: minio.data-storage:9000" \
  --user "admin:TaxBridge2025!MinIO" \
  http://minio.data-storage:9000/ | head -20

echo -e "\n=== Test Complete ==="
