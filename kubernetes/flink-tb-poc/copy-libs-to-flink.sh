#!/bin/bash

echo "======================================================"
echo "Copying libraries to Flink cluster"
echo "======================================================"

# Core Iceberg runtime (37MB - includes everything)
echo "📦 Copying Iceberg runtime..."
kubectl cp libs/iceberg-flink-runtime-2.0-1.10.0.jar data-processing/flink-jobmanager-0:/opt/flink/lib/
kubectl cp libs/iceberg-flink-runtime-2.0-1.10.0.jar data-processing/flink-taskmanager-0:/opt/flink/lib/
kubectl cp libs/iceberg-flink-runtime-2.0-1.10.0.jar data-processing/flink-taskmanager-1:/opt/flink/lib/

# Hadoop for S3 filesystem
echo "📦 Copying Hadoop libraries..."
kubectl cp libs/hadoop-common-3.4.1.jar data-processing/flink-jobmanager-0:/opt/flink/lib/
kubectl cp libs/hadoop-aws-3.4.1.jar data-processing/flink-jobmanager-0:/opt/flink/lib/

kubectl cp libs/hadoop-common-3.4.1.jar data-processing/flink-taskmanager-0:/opt/flink/lib/
kubectl cp libs/hadoop-aws-3.4.1.jar data-processing/flink-taskmanager-0:/opt/flink/lib/

kubectl cp libs/hadoop-common-3.4.1.jar data-processing/flink-taskmanager-1:/opt/flink/lib/
kubectl cp libs/hadoop-aws-3.4.1.jar data-processing/flink-taskmanager-1:/opt/flink/lib/

# AWS SDK v2 for S3
echo "📦 Copying AWS SDK libraries..."
for jar in libs/s3-2.28.11.jar libs/aws-core-2.28.11.jar libs/sdk-core-2.28.11.jar libs/auth-2.28.11.jar libs/regions-2.28.11.jar libs/utils-2.28.11.jar libs/http-client-spi-2.28.11.jar libs/url-connection-client-2.28.11.jar; do
    kubectl cp $jar data-processing/flink-jobmanager-0:/opt/flink/lib/$(basename $jar)
    kubectl cp $jar data-processing/flink-taskmanager-0:/opt/flink/lib/$(basename $jar)
    kubectl cp $jar data-processing/flink-taskmanager-1:/opt/flink/lib/$(basename $jar)
done

echo "======================================================"
echo "✅ Libraries copied successfully!"
echo "======================================================"
echo ""
echo "🔄 Restarting Flink pods to load new libraries..."
kubectl delete pod flink-taskmanager-0 flink-taskmanager-1 flink-jobmanager-0 -n data-processing

echo "⏳ Waiting for pods to restart..."
sleep 30
kubectl get pods -n data-processing

echo ""
echo "✅ Ready to submit job!"
