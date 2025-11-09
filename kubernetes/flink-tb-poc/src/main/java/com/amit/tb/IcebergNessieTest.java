package com.amit.tb;

import org.apache.flink.streaming.api.environment.StreamExecutionEnvironment;
import org.apache.flink.table.api.EnvironmentSettings;
import org.apache.flink.table.api.TableEnvironment;
import org.apache.flink.table.api.bridge.java.StreamTableEnvironment;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * Flink SQL Job to test Iceberg integration with Nessie catalog and MinIO storage.
 * 
 * This job demonstrates:
 * 1. Creating a Nessie catalog in Flink
 * 2. Creating an Iceberg table
 * 3. Inserting test data
 * 4. Querying the data
 * 5. Writing results to another Iceberg table
 */
public class IcebergNessieTest {
    
    private static final Logger LOG = LoggerFactory.getLogger(IcebergNessieTest.class);
    
    public static void main(String[] args) throws Exception {
        // Get configuration from environment variables or use defaults
        String nessieUri = System.getenv().getOrDefault("NESSIE_URI", "http://nessie.data-catalog:19120/api/v1");
        String nessieRef = System.getenv().getOrDefault("NESSIE_REF", "main");
        String warehousePath = System.getenv().getOrDefault("WAREHOUSE_PATH", "s3://tax-bridge/warehouse");
        String s3Endpoint = System.getenv().getOrDefault("S3_ENDPOINT", "http://minio.data-storage:9000");
        String s3AccessKey = System.getenv().getOrDefault("S3_ACCESS_KEY", "admin");
        String s3SecretKey = System.getenv().getOrDefault("S3_SECRET_KEY", "TaxBridge2025!MinIO");
        
        // Set AWS credentials as system properties for AWS SDK to pick up
        System.setProperty("aws.accessKeyId", s3AccessKey);
        System.setProperty("aws.secretAccessKey", s3SecretKey);
        System.setProperty("aws.region", "us-east-1");
        
        LOG.info("Starting Iceberg-Nessie Test Job");
        LOG.info("Nessie URI: {}", nessieUri);
        LOG.info("Nessie Ref: {}", nessieRef);
        LOG.info("Warehouse Path: {}", warehousePath);
        LOG.info("S3 Endpoint: {}", s3Endpoint);
        
        // Set AWS credentials as system properties for AWS SDK
        System.setProperty("aws.accessKeyId", s3AccessKey);
        System.setProperty("aws.secretAccessKey", s3SecretKey);
        System.setProperty("aws.region", "us-east-1");
        LOG.info("Set AWS SDK system properties for MinIO authentication");
        
        // Create execution environment
        StreamExecutionEnvironment env = StreamExecutionEnvironment.getExecutionEnvironment();
        env.setParallelism(1); // Use single parallelism for testing
        
        // Create table environment
        EnvironmentSettings settings = EnvironmentSettings
            .newInstance()
            .inStreamingMode()
            .build();
        
        StreamTableEnvironment tableEnv = StreamTableEnvironment.create(env, settings);
        
        LOG.info("Created Flink Table Environment");
        
        // Step 1: Create Nessie catalog
        LOG.info("Creating Nessie catalog...");
        String createCatalog = String.format(
            "CREATE CATALOG nessie WITH (\n" +
            "  'type' = 'iceberg',\n" +
            "  'catalog-impl' = 'org.apache.iceberg.nessie.NessieCatalog',\n" +
            "  'uri' = '%s',\n" +
            "  'ref' = '%s',\n" +
            "  'warehouse' = '%s',\n" +
            "  'io-impl' = 'org.apache.iceberg.aws.s3.S3FileIO',\n" +
            "  's3.endpoint' = '%s',\n" +
            "  's3.path-style-access' = 'true',\n" +
            "  's3.access-key-id' = '%s',\n" +
            "  's3.secret-access-key' = '%s',\n" +
            "  's3.region' = 'us-east-1',\n" +
            "  'client.region' = 'us-east-1'\n" +
            ")",
            nessieUri, nessieRef, warehousePath, s3Endpoint, s3AccessKey, s3SecretKey
        );
        
        tableEnv.executeSql(createCatalog);
        LOG.info("Nessie catalog created successfully");
        
        // Step 2: Use the Nessie catalog
        tableEnv.executeSql("USE CATALOG nessie");
        LOG.info("Switched to Nessie catalog");
        
        // Step 3: Create database if not exists
        LOG.info("Creating test database...");
        tableEnv.executeSql("CREATE DATABASE IF NOT EXISTS bronze");
        tableEnv.executeSql("USE bronze");
        LOG.info("Using bronze database");
        
        // Step 4: Drop table if exists (for clean test)
        LOG.info("Dropping test_transactions table if exists...");
        tableEnv.executeSql("DROP TABLE IF EXISTS test_transactions");
        
        // Step 5: Create Iceberg table
        LOG.info("Creating test_transactions table...");
        String createTable = 
            "CREATE TABLE IF NOT EXISTS test_transactions (\n" +
            "  transaction_id BIGINT,\n" +
            "  user_id STRING,\n" +
            "  amount DECIMAL(10, 2),\n" +
            "  transaction_time TIMESTAMP(3),\n" +
            "  status STRING,\n" +
            "  PRIMARY KEY (transaction_id) NOT ENFORCED\n" +
            ") WITH (\n" +
            "  'format-version' = '2',\n" +
            "  'write.upsert.enabled' = 'true'\n" +
            ")";
        
        tableEnv.executeSql(createTable);
        LOG.info("Table test_transactions created successfully");
        
        // Step 6: Insert test data
        LOG.info("Inserting test data...");
        String insertData = 
            "INSERT INTO test_transactions VALUES\n" +
            "  (1, 'user_001', 100.50, TIMESTAMP '2025-11-07 10:00:00', 'completed'),\n" +
            "  (2, 'user_002', 250.75, TIMESTAMP '2025-11-07 10:05:00', 'completed'),\n" +
            "  (3, 'user_003', 175.25, TIMESTAMP '2025-11-07 10:10:00', 'pending'),\n" +
            "  (4, 'user_001', 89.99, TIMESTAMP '2025-11-07 10:15:00', 'completed'),\n" +
            "  (5, 'user_004', 450.00, TIMESTAMP '2025-11-07 10:20:00', 'completed')";
        
        tableEnv.executeSql(insertData).await();
        LOG.info("Test data inserted successfully");
        
        // Step 7: Query the data to verify
        LOG.info("Querying test_transactions...");
        tableEnv.executeSql("SELECT * FROM test_transactions").print();
        
        // Step 8: Create aggregation table
        LOG.info("Creating user_summary table...");
        tableEnv.executeSql("DROP TABLE IF EXISTS user_summary");
        
        String createSummaryTable = 
            "CREATE TABLE IF NOT EXISTS user_summary (\n" +
            "  user_id STRING,\n" +
            "  total_transactions BIGINT,\n" +
            "  total_amount DECIMAL(10, 2),\n" +
            "  avg_amount DECIMAL(10, 2),\n" +
            "  PRIMARY KEY (user_id) NOT ENFORCED\n" +
            ") WITH (\n" +
            "  'format-version' = '2'\n" +
            ")";
        
        tableEnv.executeSql(createSummaryTable);
        LOG.info("Table user_summary created successfully");
        
        // Step 9: Aggregate and insert into summary table
        LOG.info("Calculating user summaries...");
        String aggregateInsert = 
            "INSERT INTO user_summary\n" +
            "SELECT \n" +
            "  user_id,\n" +
            "  COUNT(*) as total_transactions,\n" +
            "  SUM(amount) as total_amount,\n" +
            "  AVG(amount) as avg_amount\n" +
            "FROM test_transactions\n" +
            "WHERE status = 'completed'\n" +
            "GROUP BY user_id";
        
        tableEnv.executeSql(aggregateInsert).await();
        LOG.info("User summaries calculated and inserted");
        
        // Step 10: Query summary table
        LOG.info("Querying user_summary...");
        tableEnv.executeSql("SELECT * FROM user_summary").print();
        
        // Step 11: Show table metadata
        LOG.info("Showing table properties...");
        tableEnv.executeSql("SHOW CREATE TABLE test_transactions").print();
        
        // Step 12: List all tables
        LOG.info("Listing all tables in bronze database...");
        tableEnv.executeSql("SHOW TABLES").print();
        
        LOG.info("=================================================");
        LOG.info("Iceberg-Nessie Test Job completed successfully!");
        LOG.info("=================================================");
        LOG.info("You can now query these tables in Trino:");
        LOG.info("  SELECT * FROM nessie.bronze.test_transactions;");
        LOG.info("  SELECT * FROM nessie.bronze.user_summary;");
        LOG.info("=================================================");
    }
}
