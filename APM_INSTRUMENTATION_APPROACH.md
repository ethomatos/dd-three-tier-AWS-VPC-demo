# APM Instrumentation Approach: Manual vs Single Step

## Executive Summary

This project uses **manual ddtrace instrumentation** instead of **Single Step APM** for better control over DBM-APM correlation.

---

## The Question

> "There were already traces being sent - how was that possible if we just added APM now? Will Single Step APM cause issues?"

**Answer**: YES! Single Step APM was previously enabled and **would conflict** with manual instrumentation.

---

## What Was Happening Before

### Single Step APM (Previously Enabled) ❌

The Datadog Agent was installed with:

```bash
DD_APM_INSTRUMENTATION_ENABLED=host \
DD_APM_INSTRUMENTATION_LIBRARIES=java:1,python:3 \
```

**How it works**:
- Agent automatically injects APM tracer into **ALL** Python/Java processes
- No code changes needed
- Works via `LD_PRELOAD` injection at process start
- Instrumentation happens at the OS/host level

**Limitations**:
- ❌ Cannot configure `DD_DBM_PROPAGATION_MODE` per service
- ❌ Limited control over service naming
- ❌ Cannot customize tracer settings per application
- ❌ Global configuration affects all processes
- ❌ Harder to troubleshoot injection issues
- ❌ May instrument unintended processes

---

## Our Solution: Manual Instrumentation ✅

### Why Manual ddtrace?

We **disabled Single Step APM** and use **manual instrumentation** because:

1. ✅ **Full control over DBM propagation**
   ```python
   tracer.configure(
       service='hospital-app',
       env='hss',
   )
   ```
   Then set `DD_DBM_PROPAGATION_MODE=full` in systemd service

2. ✅ **Per-service configuration**
   - Different services can have different settings
   - Service names are explicit and controlled
   - Environment tags are consistent

3. ✅ **Better for DBM-APM correlation**
   - Guaranteed to work with `DD_DBM_PROPAGATION_MODE`
   - SQL comments are properly injected
   - Trace context is correctly propagated

4. ✅ **Explicit and clear**
   - You see the instrumentation in the code
   - Easier to debug if issues arise
   - No "magic" injection

5. ✅ **Production-grade control**
   - Can add custom spans
   - Can filter sensitive data
   - Can adjust sampling rates per service

---

## Code Comparison

### Single Step APM (OLD - Removed)

**Agent Configuration** (applied at install):
```bash
DD_APM_INSTRUMENTATION_ENABLED=host \
DD_APM_INSTRUMENTATION_LIBRARIES=python:3 \
```

**Application Code**:
```python
# No changes needed - automatic!
from flask import Flask
app = Flask(__name__)

@app.route('/')
def home():
    return "Hello"
```

**Problem**: How do you set `DD_DBM_PROPAGATION_MODE=full`? You can't!

---

### Manual ddtrace (NEW - Current)

**Agent Configuration**:
```bash
# Single Step APM DISABLED
DD_API_KEY="..." \
DD_SITE="datadoghq.com" \
DD_ENV="hss" \
```

**Application Code**:
```python
# FIRST: Initialize tracer
from ddtrace import tracer, patch_all

tracer.configure(
    service='hospital-app',
    env='hss',
)
patch_all()

# THEN: Import and use Flask
from flask import Flask
app = Flask(__name__)

@app.route('/')
def home():
    return "Hello"
```

**Systemd Service**:
```ini
Environment="DD_DBM_PROPAGATION_MODE=full"  ✅ Full control!
```

---

## Architecture: Before vs After

### BEFORE (Single Step APM)

```
┌─────────────────────────────────────────┐
│  Datadog Agent                          │
│  DD_APM_INSTRUMENTATION_ENABLED=host    │
│  DD_APM_INSTRUMENTATION_LIBRARIES=python│
└────────────┬────────────────────────────┘
             │ Auto-injects into ALL Python processes
             ↓
┌────────────────────────────────────────┐
│  Python Process (Flask App)            │
│  • No code changes                     │
│  • Automatic instrumentation           │
│  • LIMITED CONFIGURATION ❌            │
│  • Cannot set DBM_PROPAGATION_MODE ❌  │
└────────────────────────────────────────┘
             ↓
        APM Traces (basic)
```

### AFTER (Manual ddtrace)

```
┌─────────────────────────────────────────┐
│  Datadog Agent                          │
│  (Single Step APM DISABLED)             │
└─────────────────────────────────────────┘
             
             
┌────────────────────────────────────────┐
│  Python Process (Flask App)            │
│  1. Import ddtrace                     │
│  2. Configure tracer                   │
│  3. patch_all()                        │
│  4. Import Flask                       │
│                                        │
│  Environment:                          │
│  • DD_DBM_PROPAGATION_MODE=full ✅     │
│  • DD_SERVICE=hospital-app             │
│  • DD_ENV=hss                          │
└────────────┬───────────────────────────┘
             │ Sends traces with full control
             ↓
        APM Traces + DBM Correlation ✅
             │
             ↓
┌────────────────────────────────────────┐
│  SQL Queries with Trace Context        │
│  /*dddbs='hospital-app',               │
│    traceparent='00-abc123...'*/        │
│  SELECT * FROM patients                │
└────────────┬───────────────────────────┘
             │
             ↓
        DBM Query Samples
             │
             ↓
    APM ↔ DBM Correlation! 🎯
```

---

## Would Both Methods Conflict?

**YES!** Running both simultaneously would cause:

1. **Duplicate Traces**
   - Single Step APM creates traces
   - Manual ddtrace also creates traces
   - Same request shows up twice in Datadog

2. **Resource Overhead**
   - Double the memory for tracer buffers
   - Double the CPU for span creation
   - Double the network traffic

3. **Unpredictable Behavior**
   - Which tracer's configuration wins?
   - Service names might conflict
   - DBM propagation might not work correctly

4. **Debugging Nightmare**
   - Hard to know which tracer is active
   - Confusing trace data
   - Unclear which configuration is applied

---

## Migration Path (What We Did)

### Step 1: Identified the Issue ✅
```bash
# Found in common_setup:
DD_APM_INSTRUMENTATION_ENABLED=host \
DD_APM_INSTRUMENTATION_LIBRARIES=java:1,python:3 \
```

### Step 2: Disabled Single Step APM ✅
```bash
# Removed these lines from agent install:
# DD_APM_INSTRUMENTATION_ENABLED=host \
# DD_APM_INSTRUMENTATION_LIBRARIES=java:1,python:3 \
```

### Step 3: Added Manual Instrumentation ✅
```python
# In Flask app (app.py):
from ddtrace import tracer, patch_all
tracer.configure(service='hospital-app', env='hss')
patch_all()
```

### Step 4: Configured DBM Propagation ✅
```ini
# In systemd service:
Environment="DD_DBM_PROPAGATION_MODE=full"
```

---

## When to Use Each Approach

### Use Single Step APM When:
- ❌ You have many applications and want zero code changes
- ❌ You don't need DBM correlation
- ❌ You want basic APM with minimal effort
- ❌ Configuration consistency across all apps is not critical

### Use Manual ddtrace When:
- ✅ **You need DBM-APM correlation** (our use case!)
- ✅ You want full control over tracer configuration
- ✅ You need custom spans or tags
- ✅ Different services need different configurations
- ✅ You want explicit, maintainable instrumentation
- ✅ Production-grade observability is required

---

## Impact of Our Change

### Before Deployment
If we deployed with both methods:
- ❌ Duplicate traces
- ❌ Potential DBM correlation issues
- ❌ Wasted resources
- ❌ Confusing data in Datadog

### After Deployment (Current Config)
- ✅ Single, clean APM instrumentation
- ✅ Guaranteed DBM-APM correlation
- ✅ Full control over configuration
- ✅ Explicit service naming
- ✅ Optimized resource usage

---

## Verification After Deployment

### 1. Confirm Single Step APM is Disabled

```bash
# SSH to any server
ssh -J ec2-user@<BASTION_IP> ec2-user@<APP_SERVER_IP>

# Check agent configuration
sudo cat /etc/datadog-agent/datadog.yaml | grep -i apm_config

# Should NOT see:
# apm_config:
#   instrumentation:
#     enabled: true
```

### 2. Confirm Manual Tracer is Active

```bash
# Check app code
head -20 /opt/hospital_app/app.py

# Should see:
# from ddtrace import tracer, patch_all
# tracer.configure(...)
# patch_all()
```

### 3. Confirm DBM Propagation

```bash
# Check service environment
systemctl show hospital_app --property=Environment | grep DBM

# Should see:
# DD_DBM_PROPAGATION_MODE=full
```

### 4. Check SQL Comments in DB

```bash
# SSH to DB server
sudo tail -50 /var/log/mysql/general.log

# Should see queries like:
# /*dddbs='hospital-app',traceparent='00-...'*/ SELECT * FROM patients
```

---

## Summary Table

| Feature | Single Step APM | Manual ddtrace |
|---------|----------------|----------------|
| **Code Changes** | None | Add tracer init |
| **DBM Propagation** | ❌ Limited | ✅ Full control |
| **Service Naming** | Auto-detected | ✅ Explicit |
| **Custom Config** | ❌ Global only | ✅ Per-service |
| **Troubleshooting** | ❌ Harder | ✅ Easier |
| **Production Use** | ⚠️ Basic | ✅ Recommended |
| **DBM Correlation** | ❌ May not work | ✅ Guaranteed |

---

## Recommendation

**For this project**: ✅ **Hybrid Approach**

### App Server
- **Manual ddtrace instrumentation** (no Single Step APM)
- Why: DBM-APM correlation requires `DD_DBM_PROPAGATION_MODE=full`
- Configuration: `local.common_setup_no_apm`

### All Other Servers (Web, DB, Bastion, Hospital Clients)
- **Single Step APM enabled** (automatic instrumentation)
- Why: Automatic monitoring of infrastructure processes
- Configuration: `local.common_setup`

This hybrid approach gives us:
- ✅ Full DBM-APM correlation on app server
- ✅ Automatic APM coverage on all other infrastructure
- ✅ No conflicts between instrumentation methods
- ✅ Best of both worlds!

---

## References

- [Datadog DBM-APM Correlation Guide](https://docs.datadoghq.com/database_monitoring/connect_dbm_and_apm/?tab=python)
- [Datadog Python APM Setup](https://docs.datadoghq.com/tracing/setup_overview/setup/python/)
- [Single Step APM Documentation](https://docs.datadoghq.com/tracing/trace_collection/library_injection_local/)
- [ddtrace Python Library](https://ddtrace.readthedocs.io/)

---

## Conclusion

**Great catch!** Disabling Single Step APM and using manual instrumentation:

1. ✅ Prevents conflicts
2. ✅ Ensures DBM-APM correlation works
3. ✅ Gives us full control
4. ✅ Follows production best practices

This architectural decision is **critical** for achieving the full observability we need.

---

**Last Updated**: 2025-01-XX  
**Status**: ✅ Implemented - Single Step APM Disabled, Manual Instrumentation Active

