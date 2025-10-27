# Unified Service Tagging Implementation

## Overview

Implemented Datadog Unified Service Tagging across all infrastructure components. This enables proper service topology mapping, deployment tracking, and correlation between metrics, logs, traces, and database monitoring.

## Configuration Summary

### Tag Strategy

All agents now have three critical tags:
- **env**: `hss` (same across all services - identifies the environment)
- **service**: Unique per logical service (identifies service boundaries)
- **version**: `1.0` (tracks deployments per service)

### Service Mapping

| Instance | Service Tag | Why | Location |
|----------|-------------|-----|----------|
| **Web Server** | `hospital-web` | Nginx web tier | portal |
| **App Server** | `hospital-app` | Flask application tier | portal |
| **DB Server** | `hospital-db` | MySQL database tier | portal |
| **Bastion** | `bastion` | Infrastructure/jump host | portal |
| **Campus Client** | `synthetics-campus` | Synthetic monitoring | campus |
| **Clinic Client** | `synthetics-clinic` | Synthetic monitoring | clinic |

## Implementation Details

### 1. Agent-Level Tags

All agents receive service-specific tags via `/etc/datadog-agent/datadog.yaml`:

```yaml
tags:
  - service:[service-name]
  - version:1.0
  - location:[campus|clinic|portal]
```

These tags are added after the agent installation in each instance's `user_data` script.

### 2. APM Tags (App Server Only)

The App Server's APM configuration matches the agent-level tags:

```ini
DD_SERVICE=hospital-app    # Matches agent service tag
DD_ENV=hss                 # Matches agent env tag
DD_VERSION=1.0             # Matches agent version tag
DD_DBM_PROPAGATION_MODE=full  # Enables DBM-APM correlation
```

**Critical**: Agent-level and APM-level tags MUST match for proper correlation.

### 3. DBM Tags (DB Server Only)

The DB Server's DBM integration config was updated to match agent-level tags:

**Before**:
```yaml
tags:
  - env:hss
  - service:mysql  # ❌ Different from agent tag
```

**After**:
```yaml
tags:
  - env:hss
  - service:hospital-db  # ✅ Matches agent tag
  - role:database
  - tier:database
  - database:hospital_db
```

## DBM-APM Correlation Requirements

### What's Required

1. **env tag MUST match** between App and DB Server
   - App: `env:hss`
   - DB: `env:hss`
   - ✅ Required for Datadog UI filtering

2. **service tags SHOULD be different**
   - App: `service:hospital-app`
   - DB: `service:hospital-db`
   - ✅ Defines service boundaries

3. **version tags CAN be different**
   - Services deploy independently
   - ✅ Correlation still works via trace_id

### How Correlation Works

Correlation happens via **trace context in SQL comments**, not by matching service names:

```sql
SELECT * FROM patients 
/*dddbs='hospital-app',dde='hss',traceparent='00-trace_id-span_id-01'*/
```

The `trace_id` and `span_id` link APM traces to DBM queries, regardless of service names.

## Benefits

### 1. Service Topology
Datadog Service Map will show:
```
hospital-web → hospital-app → hospital-db
     ↑              ↑              ↑
  synthetics-campus/clinic
```

### 2. Unified Filtering
- Filter by `service:hospital-app` - only app server data
- Filter by `env:hss` - all services in environment
- Filter by `service:*` AND `env:hss` - all services

### 3. Deployment Tracking
- Track version changes per service
- Compare performance before/after deployments
- Correlate deployments with incidents

### 4. DBM-APM Correlation
- APM traces show database queries
- DBM queries show originating traces
- Full request → query → response visibility

### 5. Service Catalog
Each service gets its own dedicated page in Datadog with:
- Infrastructure metrics
- APM traces (where applicable)
- DBM metrics (where applicable)
- Logs
- Network monitoring

## Files Modified

1. **main.tf**:
   - Updated `local.common_setup` (removed location:portal from base tags)
   - Updated `local.common_setup_no_apm` (removed location:portal from base tags)
   - Added service tagging to Web Server user_data
   - Added service tagging to App Server user_data
   - Added service tagging to DB Server user_data
   - Updated DBM integration config (`service:mysql` → `service:hospital-db`)
   - Added service tagging to Bastion user_data

2. **hospital_vpcs.tf**:
   - Added service tagging to Campus Client user_data
   - Added service tagging to Clinic Client user_data

## Verification

After deployment, verify tags in Datadog:

1. **Infrastructure List**: Check each host shows correct `service` and `version` tags
2. **APM Services**: Verify `hospital-app` appears as a service
3. **DBM**: Verify `hospital-db` shows database metrics
4. **Service Map**: Check topology shows service connections
5. **Trace → Query Correlation**: Open APM trace, verify DB queries are linked

## Tag Reference

### Always Present (All Agents)
- `env:hss` (from `DD_ENV`)
- `availability:true`
- `performance:true`
- `ddmonitor:true`

### Per-Instance (Added to datadog.yaml)
- `service:[unique-per-service]`
- `version:1.0`
- `location:[campus|clinic|portal]`

### Integration-Specific
- APM (App Server): Uses `DD_SERVICE`, `DD_ENV`, `DD_VERSION` env vars
- DBM (DB Server): Uses `tags:` array in `mysql.d/conf.yaml`

## Best Practices Followed

1. ✅ **env** is consistent across all services (hss)
2. ✅ **service** is unique per logical service
3. ✅ **version** tracks per-service deployments
4. ✅ Agent tags match APM tags (App Server)
5. ✅ Agent tags match DBM tags (DB Server)
6. ✅ Tags added to config file (persistent across restarts)
7. ✅ DBM-APM correlation enabled via trace context

## Migration Notes

**Existing Deployments**: Instances need to be recreated or have user_data re-run to apply new tags.

**New Deployments**: Tags will be automatically applied during first boot.

**Tag Updates**: Changing service names will break historical data continuity. Plan carefully.

## Reference Documentation

- [Datadog Unified Service Tagging](https://docs.datadoghq.com/getting_started/tagging/unified_service_tagging/)
- [Datadog Service Catalog](https://docs.datadoghq.com/tracing/service_catalog/)
- [DBM-APM Correlation](https://docs.datadoghq.com/database_monitoring/connect_dbm_and_apm/)

---

**Implementation Date**: October 25, 2025  
**Environment**: hss  
**Status**: ✅ Ready for deployment

