# Accessing Trino Web UI

## Quick Access

**URL:** http://localhost:30180/ui

The Trino Web UI provides a graphical interface to monitor queries, view cluster status, and explore catalogs.

## Features Available in Web UI

### 1. **Query Monitor** (Main Page)
- View all running, queued, and completed queries
- Click on any query to see detailed execution plan
- Monitor query progress in real-time
- See resource usage per query

### 2. **Cluster Overview**
- Node status and health
- Active/queued/completed queries count
- Memory and CPU utilization
- Worker nodes (in multi-node setups)

### 3. **Query Details**
When you click on a query ID, you can see:
- **Overview Tab**: Query text, state, duration, resources used
- **Live Plan Tab**: Visual execution plan with stage details
- **Stage Performance Tab**: Detailed metrics per stage
- **JSON Tab**: Complete query information in JSON format

### 4. **Catalogs & Schemas**
- Browse available catalogs (nessie, system)
- View schemas and tables
- See table metadata

## Authentication

By default, Trino Web UI in our setup runs without authentication (for POC purposes).

For production, you should enable authentication:
```properties
# In config.properties
http-server.authentication.type=PASSWORD
http-server.https.enabled=true
```

## Using the Web UI

### Monitoring Your Queries

1. **Open Web UI**: http://localhost:30180/ui
2. **Run a query from CLI**:
   ```bash
   kubectl exec -it trino-0 -n data-catalog -- trino
   ```
3. **In Trino CLI**:
   ```sql
   CREATE SCHEMA nessie.test_data;
   CREATE TABLE nessie.test_data.sample (id INT, name VARCHAR);
   INSERT INTO nessie.test_data.sample VALUES (1, 'test');
   SELECT * FROM nessie.test_data.sample;
   ```
4. **Watch in Web UI**: See your queries appear in real-time

### Understanding Query States

- **🟢 FINISHED**: Query completed successfully
- **🔵 RUNNING**: Query is currently executing
- **🟡 QUEUED**: Query is waiting for resources
- **🔴 FAILED**: Query encountered an error
- **⚪ PLANNING**: Query is being planned by the coordinator

### Query Performance Analysis

Click on any completed query to analyze:
- **Execution Time**: How long each stage took
- **Data Processed**: Amount of data read/written
- **CPU Time**: Total CPU usage
- **Memory Usage**: Peak memory per stage
- **Splits**: How the query was parallelized

## Web UI Screenshots Explanation

### Main Dashboard
```
┌─────────────────────────────────────────────────┐
│ TRINO - Query Monitor                           │
├─────────────────────────────────────────────────┤
│ Active: 2   Queued: 0   Completed: 145         │
│                                                  │
│ Query ID          User    State     Duration   │
│ ──────────────────────────────────────────────  │
│ 20241106_103045   trino   RUNNING   2.3s       │
│ 20241106_103001   trino   FINISHED  0.8s       │
│ 20241106_102958   trino   FINISHED  1.2s       │
└─────────────────────────────────────────────────┘
```

### Query Detail View
```
┌─────────────────────────────────────────────────┐
│ Query Details - 20241106_103045                 │
├─────────────────────────────────────────────────┤
│ [Overview] [Live Plan] [Stage Performance] [JSON]
│                                                  │
│ SQL: SELECT * FROM nessie.tax_data.tax_returns │
│      WHERE fiscal_year = 2024                   │
│                                                  │
│ State: FINISHED                                 │
│ Duration: 1.245s                                │
│ CPU Time: 2.1s                                  │
│ Data Scanned: 125KB                            │
│ Rows Returned: 1,234                           │
└─────────────────────────────────────────────────┘
```

## Troubleshooting

### Web UI Not Loading
```bash
# Check if Trino pod is running
kubectl get pod trino-0 -n data-catalog

# Check Trino logs
kubectl logs trino-0 -n data-catalog

# Verify port mapping
curl -I http://localhost:30180/ui/

# Expected: HTTP/1.1 303 See Other
```

### Slow Query Performance
1. Open the query in Web UI
2. Go to "Live Plan" or "Stage Performance" tab
3. Look for:
   - **Long-running stages**: May indicate data skew
   - **High memory usage**: Table may need partitioning
   - **Many splits**: Good parallelization
   - **Few splits**: Poor parallelization

### Error Messages
The Web UI shows detailed error messages with:
- Error type (syntax, permission, execution)
- Line number in SQL (for syntax errors)
- Stage where error occurred (for execution errors)

## Best Practices

1. **Monitor Long-Running Queries**
   - Check the Web UI regularly
   - Identify and optimize slow queries
   - Use `EXPLAIN` to understand query plans

2. **Resource Management**
   - Watch memory usage in Web UI
   - If queries fail with OOM, consider:
     - Increasing Trino memory limits
     - Partitioning large tables
     - Filtering data earlier in the query

3. **Query History**
   - Review completed queries to learn patterns
   - Identify frequently-run queries for optimization
   - Use query IDs for debugging

## Advanced: REST API

The Web UI uses Trino's REST API, which you can also call directly:

```bash
# Get cluster info
curl http://localhost:30180/v1/info | jq

# Get query by ID
QUERY_ID="20241106_103045_00001_abcde"
curl http://localhost:30180/v1/query/$QUERY_ID | jq

# Get node status
curl http://localhost:30180/v1/node | jq

# Get cluster stats
curl http://localhost:30180/v1/cluster | jq
```

## Integration with Tools

### Using Trino with BI Tools
The Web UI can help you understand:
- Which queries BI tools are generating
- Performance bottlenecks
- Resource usage patterns

Popular integrations:
- **Tableau**: Use Trino JDBC driver
- **Superset**: Native Trino connector
- **Metabase**: Trino database driver
- **DBeaver**: JDBC connection

## Summary

The Trino Web UI at http://localhost:30180/ui provides:
- ✅ Real-time query monitoring
- ✅ Visual execution plans
- ✅ Performance metrics
- ✅ Cluster health status
- ✅ Catalog exploration
- ✅ Debugging information

Use it alongside the CLI for a complete Trino experience!

---

**Pro Tip**: Keep the Web UI open in a browser tab while working with Trino CLI. You'll get instant visual feedback on query execution and performance!
