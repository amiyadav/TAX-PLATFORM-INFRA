# Flink-Iceberg-Nessie Library Audit

## Overview
This document provides a comprehensive audit of all libraries used in the Flink-Iceberg-Nessie integration, mapping between `Dockerfile` (runtime libraries in `/opt/flink/lib/`) and `pom.xml` (Maven dependencies).

---

## Library Categories

### 1. Iceberg & Nessie Integration

#### 1.1 Iceberg Nessie Catalog
- **Dockerfile**: `iceberg-nessie-1.10.0.jar` (45KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>org.apache.iceberg</groupId>
      <artifactId>iceberg-nessie</artifactId>
      <version>1.10.0</version>
  </dependency>
  ```
- **Purpose**: Provides Nessie catalog implementation for Iceberg, enabling version-controlled table metadata
- **Why in Dockerfile**: Required at runtime for Nessie catalog operations
- **Status**: ✅ Matched

#### 1.2 Iceberg Flink Runtime
- **Dockerfile**: ❌ NOT in `/opt/flink/lib/` (CRITICAL: Only in shaded JAR to avoid classloading conflicts)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>org.apache.iceberg</groupId>
      <artifactId>iceberg-flink-runtime-2.0</artifactId>
      <version>1.10.0</version>
      <exclusions>
          <exclusion>
              <groupId>io.dropwizard.metrics</groupId>
              <artifactId>metrics-core</artifactId>
          </exclusion>
      </exclusions>
  </dependency>
  ```
- **Purpose**: Flink 2.0 runtime integration for Iceberg (table formats, connectors, SQL support)
- **Why NOT in Dockerfile /opt/flink/lib**: Contains shaded Dropwizard Metrics that conflict with Flink's parent classloader
- **Status**: ✅ Correctly excluded from Dockerfile, included in shaded JAR only

#### 1.3 Iceberg Core
- **Dockerfile**: Not explicitly listed (included transitively)
- **pom.xml**:
  ```xml
  <dependency>
      <groupId>org.apache.iceberg</groupId>
      <artifactId>iceberg-core</artifactId>
      <version>1.10.0</version>
  </dependency>
  ```
- **Purpose**: Core Iceberg functionality (table metadata, schema evolution, snapshots)
- **Status**: ✅ Included in shaded JAR

#### 1.4 Iceberg AWS
- **Dockerfile**: Not explicitly listed (included transitively)
- **pom.xml**:
  ```xml
  <dependency>
      <groupId>org.apache.iceberg</groupId>
      <artifactId>iceberg-aws</artifactId>
      <version>1.10.0</version>
      <exclusions>
          <exclusion>
              <groupId>software.amazon.awssdk</groupId>
              <artifactId>apache-client</artifactId>
          </exclusion>
          <exclusion>
              <groupId>software.amazon.awssdk</groupId>
              <artifactId>netty-nio-client</artifactId>
          </exclusion>
      </exclusions>
  </dependency>
  ```
- **Purpose**: S3FileIO implementation for Iceberg tables on S3/MinIO
- **Status**: ✅ Included in shaded JAR

---

### 2. Hadoop Ecosystem (S3 Filesystem Support)

#### 2.1 Hadoop Common
- **Dockerfile**: `hadoop-common-3.4.1.jar` (4.5MB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>org.apache.hadoop</groupId>
      <artifactId>hadoop-common</artifactId>
      <version>3.4.1</version>
      <exclusions>
          <!-- Vulnerable dependencies excluded, secure versions added separately -->
      </exclusions>
  </dependency>
  ```
- **Purpose**: Core Hadoop filesystem APIs, configuration, and utilities
- **Why needed**: Provides FileSystem abstraction required by Iceberg S3FileIO
- **Status**: ✅ Matched (version 3.4.1 - secure)

#### 2.2 Hadoop AWS
- **Dockerfile**: `hadoop-aws-3.4.1.jar` (845KB)
- **pom.xml**: Transitive dependency from hadoop-common
- **Purpose**: S3A filesystem implementation for Hadoop
- **Why needed**: Enables Hadoop FileSystem API to work with S3/MinIO
- **Status**: ✅ Matched (version 3.4.1 - secure)

#### 2.3 Hadoop HDFS Client
- **Dockerfile**: `hadoop-hdfs-client-3.4.1.jar` (5.3MB)
- **pom.xml**: Transitive dependency
- **Purpose**: HDFS client libraries (HdfsConfiguration, etc.)
- **Why needed**: Required by Hadoop Common initialization, even for non-HDFS storage
- **Status**: ✅ Matched

#### 2.4 Hadoop Auth
- **Dockerfile**: `hadoop-auth-3.4.1.jar` (107KB)
- **pom.xml**: Transitive dependency
- **Purpose**: Authentication mechanisms for Hadoop
- **Why needed**: Required by Hadoop Common for security context
- **Status**: ✅ Matched

#### 2.5 Hadoop MapReduce Client Core
- **Dockerfile**: `hadoop-mapreduce-client-core-3.4.1.jar` (1.7MB)
- **pom.xml**: Transitive dependency
- **Purpose**: MapReduce API classes (FileInputFormat, etc.)
- **Why needed**: Referenced by Hadoop filesystem initialization code
- **Status**: ✅ Matched

#### 2.6 Hadoop Shaded Guava
- **Dockerfile**: `hadoop-shaded-guava-1.1.1.jar` (3.2MB)
- **pom.xml**: Transitive dependency
- **Purpose**: Shaded Google Guava libraries for Hadoop
- **Why needed**: Prevents Guava version conflicts between Hadoop and Flink
- **Status**: ✅ Matched

#### 2.7 Commons Configuration2
- **Dockerfile**: `commons-configuration2-2.11.0.jar` (649KB)
- **pom.xml**: Transitive dependency
- **Purpose**: Configuration management for Hadoop
- **Why needed**: Required by Hadoop Common for reading configuration files
- **Status**: ✅ Matched

#### 2.8 Woodstox Core
- **Dockerfile**: `woodstox-core-6.7.0.jar` (1.5MB)
- **pom.xml**: Transitive dependency
- **Purpose**: XML parser for Hadoop configuration
- **Why needed**: Used by commons-configuration2 for XML parsing
- **Status**: ✅ Matched

#### 2.9 StAX2 API
- **Dockerfile**: `stax2-api-4.2.2.jar` (191KB)
- **pom.xml**: Transitive dependency
- **Purpose**: Streaming API for XML parsing
- **Why needed**: Required by woodstox-core
- **Status**: ✅ Matched

---

### 3. AWS SDK v2 (MinIO S3 Access)

#### 3.1 S3 Client
- **Dockerfile**: `s3-2.28.11.jar` (3.4MB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>software.amazon.awssdk</groupId>
      <artifactId>s3</artifactId>
      <version>2.28.11</version>
      <exclusions>
          <exclusion>
              <groupId>com.github.tomakehurst</groupId>
              <artifactId>wiremock-jre8</artifactId>
          </exclusion>
          <!-- Other vulnerable dependencies excluded -->
      </exclusions>
  </dependency>
  ```
- **Purpose**: AWS S3 client API (works with MinIO S3-compatible storage)
- **Why needed**: Primary interface for S3 operations in Iceberg S3FileIO
- **Status**: ✅ Matched (version 2.28.11 - secure)

#### 3.2 AWS Core
- **Dockerfile**: `aws-core-2.28.11.jar` (174KB)
- **pom.xml**: Transitive dependency from s3
- **Purpose**: Core AWS SDK functionality
- **Status**: ✅ Matched

#### 3.3 SDK Core
- **Dockerfile**: `sdk-core-2.28.11.jar` (944KB)
- **pom.xml**: Transitive dependency
- **Purpose**: Base SDK functionality (request/response handling, retries, etc.)
- **Status**: ✅ Matched

#### 3.4 Auth
- **Dockerfile**: `auth-2.28.11.jar` (227KB)
- **pom.xml**: Transitive dependency
- **Purpose**: AWS authentication and signing (v4 signatures)
- **Status**: ✅ Matched

#### 3.5 Regions
- **Dockerfile**: `regions-2.28.11.jar` (853KB)
- **pom.xml**: Transitive dependency
- **Purpose**: AWS region metadata and endpoints
- **Status**: ✅ Matched

#### 3.6 Utils
- **Dockerfile**: `utils-2.28.11.jar` (219KB)
- **pom.xml**: Transitive dependency
- **Purpose**: Common utility classes for AWS SDK
- **Status**: ✅ Matched

#### 3.7 HTTP Client SPI
- **Dockerfile**: `http-client-spi-2.28.11.jar` (85KB)
- **pom.xml**: Transitive dependency
- **Purpose**: HTTP client abstraction layer
- **Status**: ✅ Matched

#### 3.8 URL Connection Client
- **Dockerfile**: `url-connection-client-2.28.11.jar` (32KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>software.amazon.awssdk</groupId>
      <artifactId>url-connection-client</artifactId>
      <version>2.28.11</version>
      <exclusions>
          <!-- Vulnerable dependencies excluded -->
      </exclusions>
  </dependency>
  ```
- **Purpose**: Lightweight HTTP client using Java's URLConnection
- **Why needed**: Minimal HTTP transport for AWS SDK (no Netty dependency)
- **Status**: ✅ Matched

#### 3.9 Profiles
- **Dockerfile**: `profiles-2.28.11.jar` (49KB)
- **pom.xml**: Transitive dependency
- **Purpose**: AWS credentials profile management
- **Status**: ✅ Matched

#### 3.10 STS (Security Token Service)
- **Dockerfile**: `sts-2.28.11.jar` (499KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>software.amazon.awssdk</groupId>
      <artifactId>sts</artifactId>
      <version>2.28.11</version>
      <exclusions>
          <!-- Vulnerable dependencies excluded -->
      </exclusions>
  </dependency>
  ```
- **Purpose**: AWS STS for temporary credentials and role assumption
- **Why needed**: Part of AWS credential provider chain
- **Status**: ✅ Matched

#### 3.11 KMS (Key Management Service)
- **Dockerfile**: `kms-2.28.11.jar` (1.5MB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>software.amazon.awssdk</groupId>
      <artifactId>kms</artifactId>
      <version>2.28.11</version>
      <exclusions>
          <!-- Vulnerable dependencies excluded -->
      </exclusions>
  </dependency>
  ```
- **Purpose**: AWS KMS for S3 encryption (SSE-KMS)
- **Why needed**: Required by S3FileIO for encryption operations
- **Status**: ✅ Matched

#### 3.12 AWS Glue
- **Dockerfile**: ❌ Not included (not needed for current setup)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>software.amazon.awssdk</groupId>
      <artifactId>glue</artifactId>
      <version>2.28.11</version>
      <exclusions>
          <!-- Vulnerable dependencies excluded -->
      </exclusions>
  </dependency>
  ```
- **Purpose**: AWS Glue catalog integration (alternative to Nessie)
- **Why NOT in Dockerfile**: Using Nessie catalog, not Glue
- **Status**: ⚠️ In pom.xml but not actively used (can be removed)

---

### 4. Secure Dependency Versions (Vulnerability Fixes)

#### 4.1 Commons IO
- **Dockerfile**: `commons-io-2.20.0.jar` (551KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>commons-io</groupId>
      <artifactId>commons-io</artifactId>
      <version>2.20.0</version>
  </dependency>
  ```
- **Purpose**: File and stream utilities
- **Why explicit version**: Replaces vulnerable versions from Hadoop/AWS SDK
- **Security**: CVE fixes in 2.20.0
- **Status**: ✅ Matched

#### 4.2 Google Guava
- **Dockerfile**: `guava-33.5.0-jre.jar` (2.9MB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>com.google.guava</groupId>
      <artifactId>guava</artifactId>
      <version>33.5.0-jre</version>
  </dependency>
  ```
- **Purpose**: Google core libraries (collections, caching, utilities)
- **Why explicit version**: Replaces vulnerable versions from Hadoop
- **Security**: Multiple CVE fixes in 33.x series
- **Status**: ✅ Matched

#### 4.3 Commons Lang3
- **Dockerfile**: `commons-lang3-3.19.0.jar` (692KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>org.apache.commons</groupId>
      <artifactId>commons-lang3</artifactId>
      <version>3.19.0</version>
  </dependency>
  ```
- **Purpose**: Java utility classes (string, array, date operations)
- **Why explicit version**: Replaces vulnerable versions from AWS SDK/Hadoop
- **Security**: CVE fixes in 3.19.0
- **Status**: ✅ Matched

#### 4.4 Commons BeanUtils
- **Dockerfile**: `commons-beanutils-1.11.0.jar` (241KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>commons-beanutils</groupId>
      <artifactId>commons-beanutils</artifactId>
      <version>1.11.0</version>
  </dependency>
  ```
- **Purpose**: Java bean introspection and manipulation
- **Why explicit version**: Replaces vulnerable versions from Hadoop
- **Security**: Critical deserialization CVE fixes
- **Status**: ✅ Matched

#### 4.5 Apache Avro
- **Dockerfile**: `avro-1.12.1.jar` (702KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>org.apache.avro</groupId>
      <artifactId>avro</artifactId>
      <version>1.12.1</version>
  </dependency>
  ```
- **Purpose**: Data serialization for Iceberg metadata
- **Why explicit version**: Replaces vulnerable versions from Hadoop
- **Security**: CVE fixes in 1.12.x
- **Status**: ✅ Matched

#### 4.6 Netty Handler (and all Netty modules)
- **Dockerfile**: 
  - `netty-handler-4.2.7.Final.jar` (568KB)
  - `netty-common-4.2.7.Final.jar` (771KB)
  - `netty-buffer-4.2.7.Final.jar` (365KB)
  - `netty-transport-4.2.7.Final.jar` (549KB)
  - `netty-codec-4.2.7.Final.jar` (3.9KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>io.netty</groupId>
      <artifactId>netty-handler</artifactId>
      <version>4.2.7.Final</version>
  </dependency>
  ```
- **Purpose**: High-performance network I/O framework
- **Why needed**: Improved network performance for S3/MinIO operations
- **Security**: Latest 4.2.x version with all CVE fixes
- **Status**: ✅ Matched (updated to 4.2.7.Final)

---

### 5. Flink Connectors

#### 5.1 Kafka Connector
- **Dockerfile**: `flink-connector-kafka-4.0.1-2.0.jar` (365KB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>org.apache.flink</groupId>
      <artifactId>flink-connector-kafka</artifactId>
      <version>4.0.1-2.0</version>
  </dependency>
  ```
- **Purpose**: Flink Kafka source/sink connectors
- **Why needed**: For future Kafka integration (CDC, event streaming)
- **Status**: ✅ Matched

#### 5.2 Kafka Clients
- **Dockerfile**: Not explicitly in Dockerfile (transitively available)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>org.apache.kafka</groupId>
      <artifactId>kafka-clients</artifactId>
      <version>3.6.0</version>
  </dependency>
  ```
- **Purpose**: Kafka producer/consumer clients
- **Status**: ✅ Included in shaded JAR

#### 5.3 PostgreSQL JDBC
- **Dockerfile**: `postgresql-42.7.4.jar` (1.0MB)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>org.postgresql</groupId>
      <artifactId>postgresql</artifactId>
      <version>42.7.4</version>
  </dependency>
  ```
- **Purpose**: PostgreSQL database driver
- **Why needed**: For JDBC catalog, CDC from PostgreSQL
- **Security**: Version 42.7.4 fixes multiple CVEs
- **Status**: ✅ Matched

---

### 6. JSON Processing

#### 6.1 Jackson Databind
- **Dockerfile**: Not explicitly listed (transitively available)
- **pom.xml**: 
  ```xml
  <dependency>
      <groupId>com.fasterxml.jackson.core</groupId>
      <artifactId>jackson-databind</artifactId>
      <version>2.15.2</version>
  </dependency>
  ```
- **Purpose**: JSON serialization/deserialization
- **Why needed**: Used by AWS SDK, Iceberg metadata, Nessie API
- **Status**: ✅ Included in shaded JAR

---

## Libraries in Dockerfile NOT in pom.xml

### Old/Duplicate Libraries (Should be removed)
1. **aws-java-sdk-bundle-1.12.540.jar** (324MB)
   - **Status**: ❌ Remove - Using AWS SDK v2 (2.28.11), not v1
   - **Action**: Delete this file

2. **bundle-2.20.132.jar** (474MB)
   - **Status**: ❌ Remove - Old AWS SDK v2 bundle, using modular approach
   - **Action**: Delete this file

3. **flink-connector-kafka-3.0.1-1.17.jar** (394KB)
   - **Status**: ❌ Remove - Using 4.0.1-2.0 version
   - **Action**: Delete this file

4. **hadoop-aws-3.3.4.jar** (940KB)
   - **Status**: ❌ Remove - Using 3.4.1 version
   - **Action**: Delete this file

5. **iceberg-nessie-1.4.2.jar** (32KB)
   - **Status**: ❌ Remove - Using 1.10.0 version
   - **Action**: Delete this file

6. **postgresql-42.6.0.jar** (1.0MB)
   - **Status**: ❌ Remove - Using 42.7.4 version
   - **Action**: Delete this file

7. **s3-2.20.132.jar** (3.2MB)
   - **Status**: ❌ Remove - Using 2.28.11 version
   - **Action**: Delete this file

8. **jackson-annotations-2.15.2.jar**, **jackson-core-2.15.2.jar**, **jackson-databind-2.15.2.jar**
   - **Status**: ⚠️ Check - These might be needed, but not in Dockerfile
   - **Action**: Keep in libs/ but don't add to Dockerfile (Flink already has Jackson)

9. **iceberg-flink-runtime-2.0-1.10.0.jar** (37M)
   - **Status**: ✅ Keep in libs/ but ❌ Don't add to Dockerfile
   - **Action**: This is correct - only in shaded JAR, not in /opt/flink/lib/

---

## Libraries in pom.xml NOT explicitly in Dockerfile

These are either:
- Included in the shaded JAR (user code dependencies)
- Transitive dependencies already available through other JARs
- Provided by Flink runtime

### Transitive/Shaded Dependencies (OK)
1. **Flink base dependencies** (scope: provided) - Provided by Flink runtime
2. **Flink Table API** (scope: compile) - Included in shaded JAR
3. **iceberg-core, iceberg-aws** - Included in shaded JAR
4. **AWS Glue** - Not used (using Nessie), can be removed from pom.xml
5. **Kafka clients** - Transitive from flink-connector-kafka
6. **Jackson libraries** - Provided by Flink

---

## Summary

### Dockerfile Library Count
- **Total JARs in libs/**: 46 files
- **Should be in Dockerfile**: 31 JARs
- **Should be removed**: 8 old/duplicate JARs
- **Keep in libs/ only**: 7 JARs (for reference or future use)

### Categories Breakdown
1. **Iceberg & Nessie**: 1 JAR (iceberg-nessie only)
2. **Hadoop Ecosystem**: 9 JARs
3. **AWS SDK v2**: 11 JARs
4. **Secure Dependencies**: 6 JARs (commons-io, guava, commons-lang3, commons-beanutils, avro, netty-handler)
5. **Netty**: 5 JARs (4.2.7.Final)
6. **Connectors**: 2 JARs (kafka, postgresql)

**Total Runtime JARs**: 31 JARs (~50MB excluding Hadoop/AWS bundles)

### Critical Notes
1. ✅ **iceberg-flink-runtime** must NOT be in Dockerfile `/opt/flink/lib/` (only in shaded JAR)
2. ✅ **Dropwizard Metrics** excluded from pom.xml and maven-shade-plugin
3. ✅ All versions aligned between pom.xml and Dockerfile
4. ✅ Netty updated to 4.2.7.Final
5. ❌ Need to remove 8 old/duplicate JARs from libs/

### Next Steps
1. Remove old/duplicate JAR files from libs/
2. Update Dockerfile to remove references to old versions
3. Rebuild JAR with Maven
4. Build Docker image 1.0.7
5. Test deployment
