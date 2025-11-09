# Custom Flink image with Iceberg 1.10.0, Nessie, and S3 (MinIO) support
FROM flink:2.1.0-java17

# Switch to root to copy files
USER root

# Copy ONLY the required libraries (no old versions)
# Iceberg + Nessie (iceberg-flink-runtime is in user JAR to avoid classloading conflicts)
COPY libs/iceberg-nessie-1.10.0.jar /opt/flink/lib/

# Hadoop for S3 filesystem
# Copy Hadoop dependencies
COPY libs/hadoop-common-3.4.1.jar /opt/flink/lib/
COPY libs/hadoop-aws-3.4.1.jar /opt/flink/lib/
COPY libs/hadoop-hdfs-client-3.4.1.jar /opt/flink/lib/
COPY libs/hadoop-auth-3.4.1.jar /opt/flink/lib/
COPY libs/hadoop-mapreduce-client-core-3.4.1.jar /opt/flink/lib/
COPY libs/hadoop-shaded-guava-1.1.1.jar /opt/flink/lib/
COPY libs/commons-configuration2-2.11.0.jar /opt/flink/lib/
COPY libs/woodstox-core-6.7.0.jar /opt/flink/lib/
COPY libs/stax2-api-4.2.2.jar /opt/flink/lib/

# AWS SDK v2 (MinIO S3 access)
COPY libs/s3-2.28.11.jar /opt/flink/lib/
COPY libs/aws-core-2.28.11.jar /opt/flink/lib/
COPY libs/sdk-core-2.28.11.jar /opt/flink/lib/
COPY libs/auth-2.28.11.jar /opt/flink/lib/
COPY libs/regions-2.28.11.jar /opt/flink/lib/
COPY libs/utils-2.28.11.jar /opt/flink/lib/
COPY libs/http-client-spi-2.28.11.jar /opt/flink/lib/
COPY libs/url-connection-client-2.28.11.jar /opt/flink/lib/
COPY libs/profiles-2.28.11.jar /opt/flink/lib/
COPY libs/sts-2.28.11.jar /opt/flink/lib/
COPY libs/kms-2.28.11.jar /opt/flink/lib/

# Secure dependency versions (no vulnerabilities)
COPY libs/commons-io-2.20.0.jar /opt/flink/lib/
COPY libs/guava-33.5.0-jre.jar /opt/flink/lib/
COPY libs/commons-lang3-3.19.0.jar /opt/flink/lib/
COPY libs/commons-beanutils-1.11.0.jar /opt/flink/lib/
COPY libs/avro-1.12.1.jar /opt/flink/lib/

# Netty for improved network performance
COPY libs/netty-handler-4.2.7.Final.jar /opt/flink/lib/
COPY libs/netty-common-4.2.7.Final.jar /opt/flink/lib/
COPY libs/netty-buffer-4.2.7.Final.jar /opt/flink/lib/
COPY libs/netty-transport-4.2.7.Final.jar /opt/flink/lib/
COPY libs/netty-codec-4.2.7.Final.jar /opt/flink/lib/

# Connectors
COPY libs/flink-connector-kafka-4.0.1-2.0.jar /opt/flink/lib/
COPY libs/postgresql-42.7.4.jar /opt/flink/lib/

# Copy the Flink job JAR
COPY target/flink-tb-poc-1.0.0.jar /opt/flink/usrlib/flink-tb-poc.jar

# Ensure correct permissions
RUN chown -R flink:flink /opt/flink/lib /opt/flink/usrlib && \
    chmod -R 755 /opt/flink/lib /opt/flink/usrlib

# Switch back to flink user
USER flink

# Labels
LABEL maintainer="amit"
LABEL version="1.0.0"
LABEL description="Flink 2.1.0 + Iceberg 1.10.0 + Nessie + MinIO S3"
