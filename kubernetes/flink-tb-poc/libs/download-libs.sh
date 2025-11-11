#!/bin/bash
# Download required libraries for Flink 2.1.0 + Iceberg 1.10.0 + Nessie

BASE_URL="https://repo1.maven.org/maven2"

# Function to download with curl if file doesn't exist
download() {
    if [ ! -f "$(basename $1)" ]; then
        echo "📥 $(basename $1)"
        curl -L -O "$1"
    else
        echo "✓ $(basename $1)"
    fi
}

echo "======================================================"
echo "Downloading Iceberg + Flink + Nessie Dependencies"
echo "======================================================"
echo ""

echo "📦 Iceberg libraries..."
download "$BASE_URL/org/apache/iceberg/iceberg-nessie/1.10.0/iceberg-nessie-1.10.0.jar"

echo ""
echo "📦 Hadoop libraries..."
download "$BASE_URL/org/apache/hadoop/hadoop-common/3.4.1/hadoop-common-3.4.1.jar"
download "$BASE_URL/org/apache/hadoop/hadoop-aws/3.4.1/hadoop-aws-3.4.1.jar"
download "$BASE_URL/org/apache/hadoop/hadoop-hdfs-client/3.4.1/hadoop-hdfs-client-3.4.1.jar"
download "$BASE_URL/org/apache/hadoop/hadoop-auth/3.4.1/hadoop-auth-3.4.1.jar"
download "$BASE_URL/org/apache/hadoop/hadoop-mapreduce-client-core/3.4.1/hadoop-mapreduce-client-core-3.4.1.jar"
download "$BASE_URL/org/apache/hadoop/thirdparty/hadoop-shaded-guava/1.1.1/hadoop-shaded-guava-1.1.1.jar"
download "$BASE_URL/org/apache/commons/commons-configuration2/2.11.0/commons-configuration2-2.11.0.jar"
download "$BASE_URL/com/fasterxml/woodstox/woodstox-core/6.7.0/woodstox-core-6.7.0.jar"
download "$BASE_URL/org/codehaus/woodstox/stax2-api/4.2.2/stax2-api-4.2.2.jar"

echo ""
echo "📦 AWS SDK v2..."
download "$BASE_URL/software/amazon/awssdk/s3/2.28.11/s3-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/url-connection-client/2.28.11/url-connection-client-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/aws-core/2.28.11/aws-core-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/sdk-core/2.28.11/sdk-core-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/auth/2.28.11/auth-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/regions/2.28.11/regions-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/utils/2.28.11/utils-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/http-client-spi/2.28.11/http-client-spi-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/profiles/2.28.11/profiles-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/sts/2.28.11/sts-2.28.11.jar"
download "$BASE_URL/software/amazon/awssdk/kms/2.28.11/kms-2.28.11.jar"

echo ""
echo "📦 Secure dependencies..."
download "$BASE_URL/commons-io/commons-io/2.20.0/commons-io-2.20.0.jar"
download "$BASE_URL/com/google/guava/guava/33.5.0-jre/guava-33.5.0-jre.jar"
download "$BASE_URL/org/apache/commons/commons-lang3/3.19.0/commons-lang3-3.19.0.jar"
download "$BASE_URL/commons-beanutils/commons-beanutils/1.11.0/commons-beanutils-1.11.0.jar"
download "$BASE_URL/org/apache/avro/avro/1.12.1/avro-1.12.1.jar"

echo ""
echo "📦 Netty libraries (4.2.7.Final)..."
download "$BASE_URL/io/netty/netty-handler/4.2.7.Final/netty-handler-4.2.7.Final.jar"
download "$BASE_URL/io/netty/netty-common/4.2.7.Final/netty-common-4.2.7.Final.jar"
download "$BASE_URL/io/netty/netty-buffer/4.2.7.Final/netty-buffer-4.2.7.Final.jar"
download "$BASE_URL/io/netty/netty-transport/4.2.7.Final/netty-transport-4.2.7.Final.jar"
download "$BASE_URL/io/netty/netty-codec/4.2.7.Final/netty-codec-4.2.7.Final.jar"

echo ""
echo "📦 Connectors..."
download "$BASE_URL/org/apache/flink/flink-connector-kafka/4.0.1-2.0/flink-connector-kafka-4.0.1-2.0.jar"
download "$BASE_URL/org/postgresql/postgresql/42.7.4/postgresql-42.7.4.jar"

echo ""
echo "======================================================"
echo "✅ Download complete!"
echo "======================================================"
echo ""
echo "Total libraries: 31"
echo ""
echo "Categories:"
echo "  - Iceberg & Nessie: 1 JAR"
echo "  - Hadoop: 9 JARs"
echo "  - AWS SDK v2: 11 JARs"
echo "  - Secure dependencies: 5 JARs"
echo "  - Netty: 5 JARs"
echo "  - Connectors: 2 JARs"
