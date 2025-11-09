# Flink-Iceberg-Nessie Integration: Complete Setup Guide

## Table of Contents
1. [Overview](#overview)
2. [Architecture](#architecture)
3. [Prerequisites](#prerequisites)
4. [Environment Setup](#environment-setup)
5. [Dependency Management](#dependency-management)
6. [Building the Project](#building-the-project)
7. [Docker Image Creation](#docker-image-creation)
8. [Kubernetes Deployment](#kubernetes-deployment)
9. [Job Submission](#job-submission)
10. [Validation & Testing](#validation--testing)
11. [Troubleshooting](#troubleshooting)
12. [Production Considerations](#production-considerations)

---

## Overview

This guide provides complete step-by-step instructions for setting up a Flink 2.1.0 cluster with Apache Iceberg 1.10.0 table format, Nessie catalog for version control, and MinIO S3-compatible storage.

### What You'll Build
- **Flink 2.1.0** cluster running on Kubernetes (k3d)
- **Apache Iceberg 1.10.0** for table format and ACID transactions
- **Nessie** catalog for Git-like version control of tables
- **MinIO** for S3-compatible object storage
- **Trino** query engine for validating data
- End-to-end data pipeline with SQL support

### Key Features
- ✅ Transactional writes with ACID guarantees
- ✅ Git-like branching and tagging for data
- ✅ Time travel queries
- ✅ Schema evolution
- ✅ Multi-catalog support
- ✅ S3-compatible storage (MinIO)

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────────┐
│                         Flink 2.1.0 Cluster                          │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐          │
│  │ JobManager   │    │ TaskManager  │    │ TaskManager  │          │
│  │  (1 pod)     │    │  (2 pods)    │    │  (2 pods)    │          │
│  └──────┬───────┘    └──────────────┘    └──────────────┘          │
│         │                                                            │
│         │ Submit IcebergNessieTest.jar                             │
│         ▼                                                            │
│  ┌──────────────────────────────────────────────────────┐          │
│  │         Iceberg Flink Runtime 2.0 (1.10.0)           │          │
│  │  - Table API / SQL support                           │          │
│  │  - S3FileIO for MinIO storage                        │          │
│  │  - Nessie catalog integration                        │          │
│  └──────────────────────┬──────┬────────────────────────┘          │
└─────────────────────────┼──────┼─────────────────────────────────────┘
                          │      │
                ┌─────────┘      └──────────┐
                │                            │
                ▼                            ▼
     ┌──────────────────┐        ┌──────────────────┐
     │  Nessie Catalog  │        │   MinIO (S3)     │
     │   (REST API)     │        │   tax-bridge/    │
     │                  │        │   warehouse/     │
     │ - Table metadata │        │ - Parquet files  │
     │ - Version control│        │ - Data storage   │
     │ - Commit history │        │ - Zstd compress  │
     └──────────────────┘        └──────────────────┘
                │                            ▲
                │                            │
                │                            │
                │   ┌────────────────────────┘
                │   │
                ▼   ▼
         ┌──────────────────┐
         │      Trino       │
         │  Query Engine    │
         │                  │
         │ - Read Iceberg   │
         │ - Nessie catalog │
         │ - SQL queries    │
         └──────────────────┘
```

### Data Flow
1. **Flink Job** creates tables via SQL DDL
2. **Iceberg Runtime** converts to Iceberg table format
3. **Nessie Catalog** stores metadata & version info
4. **S3FileIO** writes Parquet files to **MinIO**
5. **Trino** reads tables via Nessie catalog connector

---

## Prerequisites

### Software Requirements
- **Docker** 20.10+ (for building images)
- **k3d** 5.0+ (Kubernetes cluster)
- **kubectl** 1.28+
- **Maven** 3.8+
- **Java** 17 (JDK)
- **curl** (for downloading libraries)

### Verify Installation
```bash
docker --version
k3d version
kubectl version --client
mvn --version
java -version
```

### Kubernetes Cluster
Ensure you have a running k3d cluster:
```bash
k3d cluster list
# Should show 'tax-bridge' cluster running with 1 server + 2 agents
```

If not running:
```bash
cd /Users/amit/Documents/git/tax-platform-infra
./setup-k3d-cluster.sh
```

### Deployed Services
Verify these services are running:
```bash
kubectl get pods -n data-catalog    # Nessie, Trino
kubectl get pods -n data-storage    # MinIO
kubectl get pods -n data-processing # Flink
```

---

## Environment Setup

### 1. Clone/Navigate to Project
```bash
cd /Users/amit/Documents/git/tax-platform-infra/kubernetes/flink-tb-poc
```

### 2. Directory Structure
```
flink-tb-poc/
├── pom.xml                      # Maven build configuration
├── Dockerfile                   # Custom Flink image
├── libs/                        # Runtime libraries (31 JARs)
│   ├── iceberg-nessie-1.10.0.jar
│   ├── hadoop-common-3.4.1.jar
│   ├── s3-2.28.11.jar
│   └── ... (28 more JARs)
├── src/
│   └── main/
│       └── java/
│           └── com/amit/tb/
│               └── IcebergNessieTest.java  # Main job
├── target/
│   └── flink-tb-poc-1.0.0.jar   # Built JAR (after mvn package)
└── LIBRARY-AUDIT.md             # This documentation
```

### 3. Verify Libraries
All 31 required libraries should be in `libs/`:
```bash
cd libs
ls -1 *.jar | wc -l
# Should output: 38 (31 runtime + 7 reference/backup)
```

Key libraries to verify:
```bash
ls -1 | grep -E "(iceberg-nessie|hadoop-common|s3-2.28|netty-handler-4.2.7)"
```

Expected output:
```
hadoop-common-3.4.1.jar
iceberg-nessie-1.10.0.jar
netty-handler-4.2.7.Final.jar
s3-2.28.11.jar
```

---

## Dependency Management

### Understanding the Dependency Strategy

#### 1. Parent Classloader (/opt/flink/lib/)
Libraries loaded by Flink's parent classloader - available to ALL jobs.

**What goes here:**
- Hadoop ecosystem (filesystem APIs)
- AWS SDK v2 (S3 client)
- Secure dependency versions
- Connectors (Kafka, PostgreSQL)
- **NOT** iceberg-flink-runtime (causes conflicts)

**Why:**
- Flink's filesystem abstraction requires these in parent
- S3 operations need Hadoop + AWS SDK at runtime
- Shared across multiple jobs

#### 2. Child Classloader (User JAR)
Libraries included in the shaded JAR - isolated per job.

**What goes here:**
- iceberg-flink-runtime-2.0 (with Dropwizard Metrics excluded)
- Flink Table API
- Job-specific dependencies

**Why:**
- Avoids classloading conflicts (especially Dropwizard Metrics)
- Child-first classloading strategy isolates dependencies

### Critical Exclusions

#### pom.xml Exclusions
```xml
<!-- Exclude from iceberg-flink-runtime -->
<exclusion>
    <groupId>io.dropwizard.metrics</groupId>
    <artifactId>metrics-core</artifactId>
</exclusion>

<!-- Exclude from maven-shade-plugin -->
<exclude>io.dropwizard.metrics:*</exclude>
<exclude>com.codahale.metrics:*</exclude>
```

**Why:** iceberg-flink-runtime contains shaded Dropwizard Metrics that conflicts with Flink's built-in version.

#### Hadoop Exclusions
Vulnerable dependencies excluded from `hadoop-common`:
- commons-io → Use 2.20.0
- guava → Use 33.5.0-jre
- commons-beanutils → Use 1.11.0
- commons-lang3 → Use 3.19.0
- avro → Use 1.12.1

**Why:** Fix CVE vulnerabilities, ensure consistent versions.

### Dependency Versions

| Component | Version | Purpose |
|-----------|---------|---------|
| Flink | 2.1.0 | Stream processing engine |
| Iceberg | 1.10.0 | Table format |
| Hadoop | 3.4.1 | Filesystem APIs (secure) |
| AWS SDK v2 | 2.28.11 | S3 client (secure) |
| Netty | 4.2.7.Final | Network I/O (secure) |
| Commons IO | 2.20.0 | File utilities (secure) |
| Guava | 33.5.0-jre | Google utilities (secure) |
| PostgreSQL | 42.7.4 | JDBC driver (secure) |

---

## Building the Project

### Step 1: Update pom.xml (if needed)

The pom.xml is already configured, but verify these key sections:

```xml
<properties>
    <flink.version>2.1.0</flink.version>
    <iceberg.version>1.10.0</iceberg.version>
    <hadoop.version>3.4.1</hadoop.version>
    <aws.sdk.version>2.28.11</aws.sdk.version>
</properties>
```

### Step 2: Clean Previous Build
```bash
cd /Users/amit/Documents/git/tax-platform-infra/kubernetes/flink-tb-poc
mvn clean
```

### Step 3: Build JAR
```bash
mvn package -DskipTests
```

**Expected output:**
```
[INFO] BUILD SUCCESS
[INFO] Total time:  XX.XXX s
[INFO] Finished at: 2025-11-09T...
```

**Artifacts created:**
- `target/flink-tb-poc-1.0.0.jar` (~180MB)
- Contains: Job code + iceberg-flink-runtime + Table API + all compile-scope dependencies

### Step 4: Verify JAR
```bash
ls -lh target/flink-tb-poc-1.0.0.jar
# Should show ~180MB

# Check main class
jar xf target/flink-tb-poc-1.0.0.jar META-INF/MANIFEST.MF
cat META-INF/MANIFEST.MF | grep Main-Class
# Should show: Main-Class: com.amit.tb.IcebergNessieTest
```

### Step 5: Verify Exclusions
Ensure Dropwizard Metrics is NOT in the JAR:
```bash
jar tf target/flink-tb-poc-1.0.0.jar | grep -i "dropwizard\|codahale" | head -5
# Should return empty or minimal results
```

Ensure iceberg-flink-runtime IS in the JAR:
```bash
jar tf target/flink-tb-poc-1.0.0.jar | grep -i "iceberg" | head -5
# Should show Iceberg classes
```

---

## Docker Image Creation

### Step 1: Review Dockerfile

The Dockerfile has been optimized for our use case. Key sections:

```dockerfile
FROM flink:2.1.0-java17

# Iceberg Nessie catalog (NOT iceberg-flink-runtime)
COPY libs/iceberg-nessie-1.10.0.jar /opt/flink/lib/

# Hadoop (9 JARs for S3 filesystem)
COPY libs/hadoop-common-3.4.1.jar /opt/flink/lib/
COPY libs/hadoop-aws-3.4.1.jar /opt/flink/lib/
# ... 7 more Hadoop JARs

# AWS SDK v2 (11 JARs for MinIO)
COPY libs/s3-2.28.11.jar /opt/flink/lib/
COPY libs/aws-core-2.28.11.jar /opt/flink/lib/
# ... 9 more AWS SDK JARs

# Secure dependencies (6 JARs)
COPY libs/commons-io-2.20.0.jar /opt/flink/lib/
# ... 5 more secure JARs

# Netty (5 JARs - 4.2.7.Final)
COPY libs/netty-handler-4.2.7.Final.jar /opt/flink/lib/
# ... 4 more Netty JARs

# Connectors (2 JARs)
COPY libs/flink-connector-kafka-4.0.1-2.0.jar /opt/flink/lib/
COPY libs/postgresql-42.7.4.jar /opt/flink/lib/

# User JAR
COPY target/flink-tb-poc-1.0.0.jar /opt/flink/usrlib/flink-tb-poc.jar
```

**Total: 31 JARs in /opt/flink/lib/ + 1 user JAR**

### Step 2: Build Docker Image
```bash
cd /Users/amit/Documents/git/tax-platform-infra/kubernetes/flink-tb-poc

docker build -t flink-iceberg-nessie:1.0.7 .
```

**Expected output:**
```
[+] Building XXs (XX/XX FINISHED)
 => [1/X] FROM docker.io/library/flink:2.1.0-java17
 => [2/X] COPY libs/iceberg-nessie-1.10.0.jar /opt/flink/lib/
 ...
 => [X/X] COPY target/flink-tb-poc-1.0.0.jar /opt/flink/usrlib/...
 => exporting to image
 => => naming to docker.io/library/flink-iceberg-nessie:1.0.7
```

**Build time:** ~20-30 seconds (with layer caching)

### Step 3: Verify Image
```bash
docker images flink-iceberg-nessie:1.0.7
```

Expected size: ~1.5-2GB

### Step 4: Inspect Image Layers
```bash
docker inspect flink-iceberg-nessie:1.0.7 | grep -A 5 "Env"
```

### Step 5: Import to k3d
```bash
k3d image import flink-iceberg-nessie:1.0.7 --cluster tax-bridge
```

**Expected output:**
```
INFO[0000] Importing image(s) into cluster 'tax-bridge'
INFO[0XXX] Importing images into nodes...
INFO[0XXX] Importing images into node 'k3d-tax-bridge-server-0'...
INFO[0XXX] Importing images into node 'k3d-tax-bridge-agent-0'...
INFO[0XXX] Importing images into node 'k3d-tax-bridge-agent-1'...
INFO[0XXX] Successfully imported image(s)
```

### Step 6: Verify Image in k3d
```bash
docker exec k3d-tax-bridge-server-0 crictl images | grep flink-iceberg-nessie
```

Should show: `flink-iceberg-nessie` with tag `1.0.7`

---

## Kubernetes Deployment

### Step 1: Update StatefulSet Image References

Update both JobManager and TaskManager StatefulSets:

```bash
cd /Users/amit/Documents/git/tax-platform-infra/kubernetes/flink

# Patch JobManager
kubectl patch statefulset flink-jobmanager -n data-processing \
  -p '{"spec":{"template":{"spec":{"containers":[{"name":"jobmanager","image":"flink-iceberg-nessie:1.0.7"}]}}}}'

# Patch TaskManager
kubectl patch statefulset flink-taskmanager -n data-processing \
  -p '{"spec":{"template":{"spec":{"containers":[{"name":"taskmanager","image":"flink-iceberg-nessie:1.0.7"}]}}}}'
```

### Step 2: Delete Old Pods
```bash
kubectl delete pod flink-jobmanager-0 -n data-processing
kubectl delete pod flink-taskmanager-0 flink-taskmanager-1 -n data-processing
```

### Step 3: Wait for Pods to Restart
```bash
sleep 90  # Wait for pods to fully initialize

kubectl get pods -n data-processing -w
```

**Expected output:**
```
NAME                    READY   STATUS    RESTARTS   AGE
flink-jobmanager-0      1/1     Running   0          XXs
flink-taskmanager-0     0/1     Running   0          XXs  (probe may show 0/1 but job works)
flink-taskmanager-1     0/1     Running   0          XXs
```

**Note:** TaskManager may show `0/1` ready due to probe timing, but it's functional if STATUS is Running.

### Step 4: Verify Flink Cluster
```bash
# Check JobManager logs
kubectl logs flink-jobmanager-0 -n data-processing --tail=50

# Should show:
# - "Starting StandaloneSessionClusterEntrypoint"
# - "Rest endpoint listening at flink-jobmanager:8081"
# - "Registering TaskManager with ResourceID..."
```

### Step 5: Check Flink Web UI (optional)
```bash
kubectl port-forward svc/flink-jobmanager -n data-processing 8081:8081
```

Open browser: http://localhost:8081

Verify:
- JobManager is running
- 2 TaskManagers registered
- 8 task slots available (4 per TaskManager)

---

## Job Submission

### Step 1: Understand the Job

The `IcebergNessieTest.java` job performs these operations:

1. **Sets AWS credentials via System properties**
   ```java
   System.setProperty("aws.accessKeyId", "admin");
   System.setProperty("aws.secretAccessKey", "TaxBridge2025!MinIO");
   System.setProperty("aws.region", "us-east-1");
   ```
   **Why:** Iceberg S3FileIO credential provider chain needs System properties for MinIO.

2. **Creates Nessie catalog**
   ```java
   tEnv.executeSql(
       "CREATE CATALOG nessie WITH (" +
       " 'type' = 'iceberg'," +
       " 'catalog-impl' = 'org.apache.iceberg.nessie.NessieCatalog'," +
       " 'uri' = 'http://nessie.data-catalog:19120/api/v1'," +
       " 'ref' = 'main'," +
       " 'warehouse' = 's3://tax-bridge/warehouse'," +
       " 'io-impl' = 'org.apache.iceberg.aws.s3.S3FileIO'," +
       " 's3.endpoint' = 'http://minio.data-storage:9000'" +
       ")"
   );
   ```

3. **Creates test_transactions table**
   ```sql
   CREATE TABLE test_transactions (
       transaction_id BIGINT PRIMARY KEY NOT ENFORCED,
       user_id VARCHAR,
       amount DECIMAL(10,2),
       transaction_time TIMESTAMP(6),
       status VARCHAR
   ) WITH ('format-version' = '2', 'write.parquet.compression-codec' = 'zstd')
   ```

4. **Inserts sample data (5 transactions)**

5. **Creates user_summary table with aggregations**
   ```sql
   CREATE TABLE user_summary AS
   SELECT 
       user_id,
       SUM(amount) as total_amount,
       COUNT(*) as total_transactions,
       AVG(amount) as avg_amount
   FROM test_transactions
   GROUP BY user_id
   ```

6. **Queries both tables and displays results**

### Step 2: Submit Job

```bash
kubectl exec -n data-processing flink-jobmanager-0 -- \
  /opt/flink/bin/flink run \
  -c com.amit.tb.IcebergNessieTest \
  /opt/flink/usrlib/flink-tb-poc.jar
```

### Step 3: Monitor Job Execution

Watch the output in real-time. Expected flow:

```
Job has been submitted with JobID XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX

=== Creating Nessie catalog ===
OK

=== Creating database bronze ===
OK

=== Creating test_transactions table ===
OK

=== Inserting sample transaction data ===
OK

=== Transaction Data ===
+I[1, user_001, 100.50, 2025-11-07T10:00, completed]
+I[2, user_002, 250.75, 2025-11-07T10:05, completed]
+I[3, user_003, 175.25, 2025-11-07T10:10, pending]
+I[4, user_001, 89.99, 2025-11-07T10:15, completed]
+I[5, user_004, 450.00, 2025-11-07T10:20, completed]

=== Creating user_summary table with aggregations ===
OK

=== User Summary (Aggregated Data) ===
+I[user_004, 450.00, 1, 450.00]
+I[user_002, 250.75, 1, 250.75]
+I[user_001, 190.49, 2, 95.25]

=== Table Metadata ===
Catalog: nessie
Nessie Commit ID: XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
S3 Warehouse: s3://tax-bridge/warehouse
S3 Endpoint: http://minio.data-storage:9000

=== Tables in bronze schema ===
test_transactions
user_summary

Program execution finished
Job with JobID XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX has finished.
```

### Step 4: Verify Job Completion

```bash
# Check Flink Web UI or logs
kubectl logs flink-jobmanager-0 -n data-processing --tail=100 | grep -i "job.*finished"
```

Expected: "Job with JobID ... has finished."

---

## Validation & Testing

### Test 1: Verify Tables in Trino

#### Connect to Trino
```bash
kubectl exec -it trino-0 -n data-catalog -- \
  trino --catalog nessie --schema bronze
```

#### List Tables
```sql
SHOW TABLES;
```

Expected output:
```
    Table
------------------
 test_transactions
 user_summary
(2 rows)
```

#### Query test_transactions
```sql
SELECT * FROM test_transactions ORDER BY transaction_id;
```

Expected output (5 rows):
```
 transaction_id | user_id | amount  | transaction_time        | status
----------------+---------+---------+-------------------------+-----------
              1 | user_001|  100.50 | 2025-11-07 10:00:00.000 | completed
              2 | user_002|  250.75 | 2025-11-07 10:05:00.000 | completed
              3 | user_003|  175.25 | 2025-11-07 10:10:00.000 | pending
              4 | user_001|   89.99 | 2025-11-07 10:15:00.000 | completed
              5 | user_004|  450.00 | 2025-11-07 10:20:00.000 | completed
(5 rows)
```

#### Query user_summary
```sql
SELECT * FROM user_summary ORDER BY total_amount DESC;
```

Expected output (3 rows):
```
 user_id | total_amount | total_transactions | avg_amount
---------+--------------+--------------------+------------
 user_004|       450.00 |                  1 |     450.00
 user_002|       250.75 |                  1 |     250.75
 user_001|       190.49 |                  2 |      95.25
(3 rows)
```

### Test 2: Verify Iceberg Table Properties

```sql
SELECT * FROM "test_transactions$properties" 
WHERE key IN ('format', 'location', 'format-version', 'write.parquet.compression-codec');
```

Expected output:
```
 key                              | value
----------------------------------+--------------------------------------------------
 format                           | iceberg/parquet
 location                         | s3://tax-bridge/warehouse/bronze/test_transactions_...
 format-version                   | 2
 write.parquet.compression-codec  | zstd
```

### Test 3: Verify Iceberg Snapshots (Version History)

```sql
SELECT committed_at, snapshot_id, operation, summary
FROM "test_transactions$snapshots"
ORDER BY committed_at DESC
LIMIT 5;
```

Expected: Shows snapshot timestamp, operation type (overwrite/append), and Flink job metadata.

### Test 4: Verify Data in MinIO

```bash
# List warehouse directory
kubectl exec -it minio-0 -n data-storage -- \
  mc ls minio/tax-bridge/warehouse/bronze/

# Should show:
# test_transactions_XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX/
# user_summary_XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX/
```

### Test 5: Verify Nessie Commit

```bash
# Check Nessie commit log
kubectl exec trino-0 -n data-catalog -- \
  curl -s http://nessie.data-catalog:19120/api/v1/trees/main/log | jq '.logEntries[0]'
```

Expected: Shows commit with Iceberg table operations.

---

## Troubleshooting

### Issue 1: ClassNotFoundException for Iceberg classes

**Symptoms:**
```
java.lang.ClassNotFoundException: org.apache.iceberg.nessie.NessieCatalog
```

**Root Cause:** iceberg-nessie JAR missing from /opt/flink/lib/

**Solution:**
```bash
# Verify JAR exists in Docker image
docker run --rm flink-iceberg-nessie:1.0.7 ls /opt/flink/lib/ | grep iceberg

# Should show: iceberg-nessie-1.10.0.jar

# If missing, rebuild Docker image
```

### Issue 2: S3 Authentication Failed (403)

**Symptoms:**
```
S3Exception: The Access Key Id you provided does not exist in our records (Service: S3, Status Code: 403)
```

**Root Cause:** Credentials not properly set via System.setProperty()

**Solution:**
Verify `IcebergNessieTest.java` lines 30-38:
```java
System.setProperty("aws.accessKeyId", "admin");
System.setProperty("aws.secretAccessKey", "TaxBridge2025!MinIO");
System.setProperty("aws.region", "us-east-1");
```

Must be set BEFORE creating TableEnvironment.

### Issue 3: Dropwizard Metrics Classloading Conflict

**Symptoms:**
```
LinkageError: loader constraint violation: loader 'app' wants to load class com.codahale.metrics.Histogram
```

**Root Cause:** iceberg-flink-runtime in /opt/flink/lib/ conflicts with Flink's Metrics

**Solution:**
Ensure iceberg-flink-runtime is NOT in Dockerfile /opt/flink/lib/:
```bash
docker run --rm flink-iceberg-nessie:1.0.7 ls /opt/flink/lib/ | grep iceberg-flink-runtime
# Should return EMPTY
```

Should only be in shaded JAR.

### Issue 4: Hadoop/S3 NoClassDefFoundError

**Symptoms:**
```
NoClassDefFoundError: org/apache/hadoop/mapreduce/lib/input/FileInputFormat
```

**Root Cause:** Missing Hadoop transitive dependencies

**Solution:**
Verify all 9 Hadoop JARs in Dockerfile:
1. hadoop-common-3.4.1.jar
2. hadoop-aws-3.4.1.jar
3. hadoop-hdfs-client-3.4.1.jar
4. hadoop-auth-3.4.1.jar
5. hadoop-mapreduce-client-core-3.4.1.jar
6. hadoop-shaded-guava-1.1.1.jar
7. commons-configuration2-2.11.0.jar
8. woodstox-core-6.7.0.jar
9. stax2-api-4.2.2.jar

### Issue 5: Flink SQL ORDER BY Not Supported

**Symptoms:**
```
TableException: Sort on a non-time-attribute field is not supported
```

**Root Cause:** Flink streaming mode doesn't support ORDER BY on non-time fields

**Solution:**
Remove ORDER BY from queries or switch to batch mode:
```java
env.setRuntimeMode(RuntimeExecutionMode.BATCH);
```

### Issue 6: TaskManager Shows 0/1 Ready

**Symptoms:**
```
flink-taskmanager-0     0/1     Running
```

**Root Cause:** Readiness probe timing issue (TCP check on port 6122)

**Impact:** Cosmetic only - job execution still works

**Solution (if needed):**
Update TaskManager StatefulSet readiness probe:
```yaml
readinessProbe:
  tcpSocket:
    port: 6122
  initialDelaySeconds: 90  # Increase from 30
  periodSeconds: 10
```

---

## Production Considerations

### 1. Resource Configuration

Current setup uses default resources. For production:

```yaml
# flink-jobmanager-statefulset.yaml
resources:
  requests:
    cpu: "2"
    memory: "4Gi"
  limits:
    cpu: "4"
    memory: "8Gi"

# flink-taskmanager-statefulset.yaml
resources:
  requests:
    cpu: "4"
    memory: "8Gi"
  limits:
    cpu: "8"
    memory: "16Gi"
```

### 2. Checkpointing & State Backend

Add to Flink configuration:
```yaml
# Checkpointing to S3
state.backend: rocksdb
state.checkpoints.dir: s3://tax-bridge/checkpoints
state.savepoints.dir: s3://tax-bridge/savepoints
execution.checkpointing.interval: 60000  # 1 minute
execution.checkpointing.mode: EXACTLY_ONCE
```

### 3. High Availability

Enable Flink HA with Kubernetes:
```yaml
high-availability: org.apache.flink.kubernetes.highavailability.KubernetesHaServicesFactory
high-availability.storageDir: s3://tax-bridge/ha
kubernetes.cluster-id: flink-iceberg-prod
```

### 4. Monitoring

**Prometheus Metrics:**
```yaml
# flink-configmap.yaml
metrics.reporter.prom.class: org.apache.flink.metrics.prometheus.PrometheusReporter
metrics.reporter.prom.port: 9249
```

**Grafana Dashboards:**
- Flink jobs & checkpoints
- TaskManager CPU/memory
- Iceberg table operations
- S3 I/O metrics

### 5. Security

**MinIO Access:**
```java
// Use IAM roles instead of static credentials
// Remove System.setProperty() for credentials
// Configure AWS credential provider chain
```

**Network Policies:**
```yaml
# Restrict access to Nessie, MinIO, Trino
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: flink-network-policy
```

**Encryption:**
```yaml
# S3 encryption
s3.sse.enabled: true
s3.sse.type: SSE-S3  # or SSE-KMS

# Flink SSL/TLS
security.ssl.enabled: true
```

### 6. Scaling

**TaskManager Horizontal Scaling:**
```bash
kubectl scale statefulset flink-taskmanager -n data-processing --replicas=4
```

**Auto-scaling (HPA):**
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: flink-taskmanager-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: StatefulSet
    name: flink-taskmanager
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
```

### 7. Backup & Recovery

**Nessie Commits:**
```bash
# Export Nessie catalog metadata
kubectl exec nessie-0 -n data-catalog -- \
  curl -X GET http://localhost:19120/api/v1/trees/main/log > nessie-backup.json
```

**MinIO Snapshots:**
```bash
# Use MinIO versioning for data protection
mc version enable minio/tax-bridge
mc retention set --default GOVERNANCE "30d" minio/tax-bridge
```

**Flink Savepoints:**
```bash
# Trigger savepoint before deployments
kubectl exec flink-jobmanager-0 -n data-processing -- \
  /opt/flink/bin/flink savepoint <job-id> s3://tax-bridge/savepoints
```

---

## Summary Checklist

### Pre-Deployment
- [ ] k3d cluster running (1 server + 2 agents)
- [ ] All services deployed (Nessie, MinIO, Trino, Flink)
- [ ] 31 JAR libraries in `libs/` directory
- [ ] pom.xml configured with correct versions
- [ ] Dockerfile updated with Netty 4.2.7.Final

### Build Phase
- [ ] Maven build successful (`mvn clean package`)
- [ ] JAR artifact created (~180MB)
- [ ] iceberg-flink-runtime in JAR (not in Dockerfile)
- [ ] Dropwizard Metrics excluded

### Docker Phase
- [ ] Docker image built (flink-iceberg-nessie:1.0.7)
- [ ] Image imported to k3d cluster
- [ ] Image visible on all k3d nodes

### Deployment Phase
- [ ] StatefulSets updated to version 1.0.7
- [ ] Pods restarted successfully
- [ ] JobManager running (1/1 Ready)
- [ ] TaskManagers running (may show 0/1 but functional)
- [ ] Flink Web UI accessible

### Job Submission
- [ ] Job submitted successfully
- [ ] test_transactions table created (5 rows)
- [ ] user_summary table created (3 rows)
- [ ] Job completed without errors

### Validation
- [ ] Tables visible in Trino SHOW TABLES
- [ ] Data queryable in Trino
- [ ] Iceberg properties confirmed (format, version, compression)
- [ ] Snapshots visible in Iceberg metadata
- [ ] Data files in MinIO (s3://tax-bridge/warehouse)
- [ ] Nessie commit recorded

---

## Next Steps

1. **Explore Iceberg Features:**
   - Schema evolution (ALTER TABLE ADD COLUMN)
   - Time travel (SELECT ... FOR SYSTEM_TIME AS OF)
   - Partition evolution
   - MERGE/UPSERT operations

2. **CDC Integration:**
   - Connect Debezium to PostgreSQL
   - Stream changes to Kafka
   - Consume in Flink and write to Iceberg

3. **Advanced Analytics:**
   - Join Iceberg tables with streaming sources
   - Windowed aggregations
   - Complex event processing

4. **Nessie Branching:**
   - Create feature branches for data
   - Test transformations on branches
   - Merge back to main

5. **Production Hardening:**
   - Enable checkpointing
   - Configure HA
   - Set up monitoring
   - Implement backup/recovery

---

## References

- [Flink Documentation](https://nightlies.apache.org/flink/flink-docs-release-2.1/)
- [Iceberg Documentation](https://iceberg.apache.org/docs/1.10.0/)
- [Nessie Documentation](https://projectnessie.org/docs/)
- [Trino-Iceberg](https://trino.io/docs/current/connector/iceberg.html)
- [MinIO Documentation](https://min.io/docs/)

---

**Document Version:** 1.0  
**Last Updated:** November 9, 2025  
**Author:** Flink-Iceberg-Nessie Integration Team
