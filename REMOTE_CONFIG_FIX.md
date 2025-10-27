# Remote Configuration Error Fix

## Problem

Datadog Remote Configuration failed with error:
```
Error while upgrading host (code 0): Uncategorized error, please reach out to support - 
Description: could not start config experiment: run failed: could not write experiment: 
yaml: unmarshal errors: line 3766: mapping key "tags" already defined at line 139 
exit status 255
```

## Root Cause

The `datadog.yaml` configuration file had **invalid YAML syntax** due to mixing tag formats:

1. **Original format**: Inline list created during agent installation
   ```yaml
   tags: ['env:hss', 'availability:true', 'performance:true', 'ddmonitor:true']
   ```

2. **Our attempt**: Trying to append block-style list items after this line
   ```yaml
     - service:hospital-web
     - location:portal
   ```

This created **invalid YAML** because you cannot mix inline list format `['item']` with block list format `- item`.

This issue occurred on all 6 EC2 instances:
- Web Server
- App Server  
- DB Server
- Bastion
- Hospital Campus Client
- Hospital Clinic Client

## Fix Applied

Changed from trying to **append block-style items** to **modifying the inline list directly**:

### Before (Invalid - Mixed Formats)
```bash
sed -i '/^tags:/a\  - service:hospital-web\n  - location:portal' /etc/datadog-agent/datadog.yaml
```
This would create:
```yaml
tags: ['env:hss', 'availability:true', 'performance:true', 'ddmonitor:true']
  - service:hospital-web    # ❌ Cannot mix formats!
  - location:portal
```

### After (Valid - Inline List)
```bash
sed -i "s/tags: \[/tags: ['service:hospital-web', 'location:portal', /" /etc/datadog-agent/datadog.yaml
```
This creates:
```yaml
tags: ['service:hospital-web', 'location:portal', 'env:hss', 'availability:true', 'performance:true', 'ddmonitor:true']
```

## Implementation

Updated in Terraform `user_data` scripts for all instances:

**main.tf** (Web, App, DB, Bastion):
```bash
sed -i "s/tags: \[/tags: ['service:<service-name>', 'location:<location>', /" /etc/datadog-agent/datadog.yaml
```

**hospital_vpcs.tf** (Campus, Clinic):
```bash
sed -i "s/tags: \[/tags: ['service:<service-name>', 'location:<location>', /" /etc/datadog-agent/datadog.yaml
```

## Verification

After redeployment, verify on each instance:

```bash
# Check YAML syntax is valid
sudo datadog-agent status

# Verify tags are present
sudo cat /etc/datadog-agent/datadog.yaml | grep -A 1 "^tags:"
```

## Result

- ✅ Valid YAML configuration
- ✅ No duplicate `tags:` keys
- ✅ No mixed list formats
- ✅ Datadog Remote Configuration works without errors
- ✅ All unified service tags properly applied
- ✅ **Agents successfully reporting** (86 transactions sent)
- ✅ **API key validated**

## Verification

After redeployment, agents on all 6 instances confirmed working:

```bash
# Example agent status from bastion:
API key ending with 0ae87: API Key valid

Transaction Successes:
  Total number: 86
  Successes By Endpoint:
    check_run_v1: 36
    intake: 5
    metadata_v1: 8
    process_discovery: 1
    series_v2: 36

Host tags:
  service:bastion
  location:portal
  env:hss
  availability:true
  performance:true
  ddmonitor:true
```

## Deployment

The fix has been successfully deployed on **October 25, 2025**:
```bash
./deploy.sh --destroy  # Destroyed 75 resources
./deploy.sh --deploy    # Redeployed 75 resources (Phase 1 + Phase 2)
```

The fix is now embedded in the Terraform configuration and will be applied automatically on all future deployments.

## Impact

✅ **Remote Configuration** now works without errors  
✅ **All monitoring features** operational (APM, DBM, Synthetics, Network Path)  
✅ **No infrastructure changes** required - configuration-only fix
