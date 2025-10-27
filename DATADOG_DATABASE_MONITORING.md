# Datadog Database Monitoring Setup

## Overview

The MySQL database instance has been configured for **Datadog Database Monitoring (DBM)** following the official [Datadog MySQL DBM Setup Guide](https://docs.datadoghq.com/database_monitoring/setup_mysql/selfhosted/?tab=mysql57).

This enables deep visibility into database performance, query execution, schema changes, and resource utilization.

---

## What Was Configured

### 1. MySQL Performance Schema

**File**: `/etc/my.cnf.d/datadog.cnf`

The following MySQL settings were enabled:

```ini
[mysqld]
# Enable performance_schema for Datadog Database Monitoring
performance_schema = ON
max_digest_length = 4096
performance_schema_max_digest_length = 4096
performance_schema_max_sql_text_length = 4096

# Event collection configuration
performance-schema-consumer-events-statements-current = ON
performance-schema-consumer-events-waits-current = ON
performance-schema-consumer-events-statements-history-long = ON
performance-schema-consumer-events-statements-history = ON

# Allow remote connections
bind-address = 0.0.0.0
```

**Purpose**: Enables MySQL's performance instrumentation system for detailed query and event tracking.

---

### 2. Datadog MySQL User

A dedicated `datadog` user was created with the following permissions:

```sql
CREATE USER 'datadog'@'%' IDENTIFIED BY 'DatadogDBM2024!';

-- Replication metrics
GRANT REPLICATION CLIENT ON *.* TO 'datadog'@'%';

-- Process list and connections
GRANT PROCESS ON *.* TO 'datadog'@'%';

-- Performance schema access
GRANT SELECT ON performance_schema.* TO 'datadog'@'%';

-- MySQL system tables
GRANT SELECT ON mysql.* TO 'datadog'@'%';

-- Schema collection (all databases)
GRANT SELECT ON *.* TO 'datadog'@'%';
```

**Purpose**: Provides the Datadog Agent with read-only access to collect database metrics without impacting application users.

---

### 3. Runtime Consumers

The following performance schema consumers were enabled at runtime:

```sql
UPDATE performance_schema.setup_consumers 
SET enabled = 'YES' 
WHERE name LIKE 'events_statements_%';

UPDATE performance_schema.setup_consumers 
SET enabled = 'YES' 
WHERE name LIKE 'events_waits_%';

UPDATE performance_schema.setup_consumers 
SET enabled = 'YES' 
WHERE name = 'statements_digest';
```

**Purpose**: Activates real-time collection of query execution and wait events.

---

### 4. Datadog Agent Configuration

**File**: `/etc/datadog-agent/conf.d/mysql.d/conf.yaml`

The Datadog Agent MySQL integration was configured with DBM enabled:

```yaml
init_config:

instances:
  - dbm: true                    # Enable Database Monitoring
    host: localhost
    port: 3306
    username: datadog
    password: DatadogDBM2024!
    
    # Schema collection
    collect_schemas:
      enabled: true
    
    # Custom queries for patient table monitoring
    custom_queries:
      - query: SELECT COUNT(*) as patient_count FROM hospital_db.patients;
        columns:
          - name: mysql.custom.patient_count
            type: gauge
        tags:
          - database:hospital_db
          - table:patients
    
    # Tags for organization
    tags:
      - env:hss
      - service:mysql
      - role:database
      - tier:database
      - database:hospital_db
```

**Key Features**:
- ✅ **DBM Enabled**: `dbm: true`
- ✅ **Schema Collection**: Tracks table structures and changes
- ✅ **Custom Queries**: Monitors patient record count
- ✅ **Proper Tagging**: For filtering and grouping in Datadog

---

### 5. MySQL Log Collection

**File**: `/etc/datadog-agent/conf.d/mysql.d/logs.yaml`

Three types of MySQL logs are collected:

```yaml
logs:
  # Error logs
  - type: file
    path: /var/log/mysql/error.log
    source: mysql
    service: mysql
    
  # Slow query logs (queries > 2 seconds)
  - type: file
    path: /var/log/mysql/slow-query.log
    source: mysql
    service: mysql
    log_processing_rules:
      - type: multi_line
        name: new_slow_query_log_entry
        pattern: "# Time:"
        
  # General query logs
  - type: file
    path: /var/log/mysql/general.log
    source: mysql
    service: mysql
```

**Log Files Enabled**:
- 📋 **Error Log**: MySQL server errors and warnings
- 🐌 **Slow Query Log**: Queries taking > 2 seconds
- 📝 **General Log**: All executed queries

---

## What You'll See in Datadog

Once the database instance is deployed, you'll have access to:

### 1. Database Monitoring Dashboard
Navigate to: **Datadog UI → APM → Database Monitoring**

**Metrics Available**:
- 📊 **Query Performance**: Execution time, frequency, errors
- 🔍 **Explain Plans**: Query execution plans for optimization
- 📈 **Database Load**: CPU, memory, connections
- ⏱️ **Wait Events**: Lock waits, I/O waits
- 🗄️ **Schema Details**: Table structures, indexes, foreign keys

### 2. Query Samples
- View actual SQL queries being executed
- See normalized queries with execution statistics
- Identify slow or problematic queries

### 3. Custom Metrics
- `mysql.custom.patient_count`: Real-time count of patient records

### 4. Log Analysis
- **Error Log**: Track database errors and crashes
- **Slow Query Log**: Identify performance bottlenecks
- **General Log**: Audit all database activity

---

## Credentials Reference

| Credential | Value | Purpose |
|------------|-------|---------|
| **Root Password** | `RootPass2024!` | MySQL root admin |
| **Application User** | `hospital_app` | Used by Flask app |
| **App Password** | `Hospital2024!` | App user password |
| **Datadog User** | `datadog` | DBM monitoring |
| **Datadog Password** | `DatadogDBM2024!` | DBM user password |

---

## Verification Steps

After deployment, verify DBM is working:

### 1. Check MySQL Performance Schema

SSH to the DB server via bastion:
```bash
ssh -J ec2-user@<BASTION_IP> ec2-user@<DB_PRIVATE_IP>
mysql -u datadog -pDatadogDBM2024! -e "SELECT * FROM performance_schema.setup_consumers WHERE name LIKE 'events_%' LIMIT 5;"
```

**Expected**: All consumers should show `enabled = YES`

### 2. Check Datadog Agent Status

On the DB server:
```bash
sudo datadog-agent status | grep -A 20 mysql
```

**Expected**:
```
mysql (7.x.x)
--------------
  Instance ID: mysql:localhost:3306 [OK]
  Configuration Source: file:/etc/datadog-agent/conf.d/mysql.d/conf.yaml
  Total Runs: X
  Metric Samples: Last Run: XXX, Total: XXXX
  Events: Last Run: 0, Total: 0
  Database Monitoring Query Metrics: OK
  Database Monitoring Query Samples: OK
```

### 3. Check Datadog UI

1. Go to **Datadog UI → Database Monitoring**
2. Select **MySQL** as the database type
3. Look for host: `server-3-db` or private IP
4. Verify queries are appearing

---

## Performance Impact

### Resource Usage
- **CPU**: Minimal (<5% increase for performance_schema)
- **Memory**: ~50-100MB additional for performance_schema buffers
- **Disk I/O**: Slight increase from logging
- **Network**: ~1-2 MB/hour data sent to Datadog

### Benefits
- ✅ Identify slow queries before they become critical
- ✅ Track schema changes automatically
- ✅ Monitor connection pool utilization
- ✅ Detect query anomalies with Watchdog
- ✅ Correlate database performance with APM traces

---

## Troubleshooting

### Issue: Agent can't connect to MySQL

**Check**:
```bash
mysql -u datadog -pDatadogDBM2024! -h localhost -e "SELECT 1;"
```

**Fix**: Verify user exists and password is correct

### Issue: No query samples appearing

**Check**:
```bash
mysql -u datadog -pDatadogDBM2024! -e "SELECT * FROM performance_schema.events_statements_summary_by_digest LIMIT 5;"
```

**Fix**: Verify performance_schema is enabled and consumers are ON

### Issue: Schema collection not working

**Check**:
```bash
mysql -u datadog -pDatadogDBM2024! -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='hospital_db';"
```

**Fix**: Verify datadog user has SELECT on *.* (for schema visibility)

---

## References

- [Datadog MySQL DBM Setup Guide](https://docs.datadoghq.com/database_monitoring/setup_mysql/selfhosted/?tab=mysql57)
- [MySQL Performance Schema Documentation](https://dev.mysql.com/doc/refman/8.0/en/performance-schema.html)
- [Datadog Database Monitoring Overview](https://docs.datadoghq.com/database_monitoring/)

---

## Deployment

The database instance is configured via Terraform in `main.tf`. When you deploy:

```bash
./deploy.sh --deploy
```

All DBM configuration will be automatically applied during instance initialization.

**Note**: The database instance uses `user_data_replace_on_change = true`, so any changes to the configuration will trigger instance replacement.

---

## Next Steps

After deployment:

1. ✅ Verify DBM is working (see Verification Steps above)
2. 📊 Create custom dashboards in Datadog for your patient database
3. 🔔 Set up alerts for:
   - Slow query thresholds
   - Connection pool exhaustion
   - High query error rates
4. 🔍 Use Explain Plans to optimize slow queries
5. 📈 Monitor schema changes over time

---

**Last Updated**: $(date)
**Configuration Version**: 1.0

