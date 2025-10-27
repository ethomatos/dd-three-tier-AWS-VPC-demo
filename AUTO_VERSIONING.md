# Automatic Version Incrementing for App Server

## Overview

The App Server (`hospital-app`) now features automatic version incrementing to simulate application releases. Every time the instance is restarted or recreated, the version automatically increments, enabling deployment tracking and version-based analysis in Datadog.

## Version Scheme

**Pattern**: MAJOR.MINOR (e.g., 1.0, 1.1, 1.2, ..., 1.9, 2.0, 2.1, ...)

**Increment Logic**:
- Minor version increments by 1 (0 → 1 → 2 → ... → 9)
- When minor reaches 9, major increments by 1 and minor resets to 0
- Examples:
  - `1.0` → `1.1` → `1.2` → ... → `1.9` → `2.0` → `2.1` → ... → `2.9` → `3.0`

## How It Works

### 1. Version Storage

Version is persisted in: `/var/lib/hospital-app/version`

- Survives application restarts
- Survives EC2 instance reboots
- Does NOT survive instance replacement (resets to 1.0)

### 2. Version Logic (user_data script)

On every instance boot:

```bash
VERSION_FILE="/var/lib/hospital-app/version"

if [ -f "$VERSION_FILE" ]; then
  # Read current version
  CURRENT_VERSION=$(cat "$VERSION_FILE")
  
  # Parse major.minor
  MAJOR=$(echo "$CURRENT_VERSION" | cut -d. -f1)
  MINOR=$(echo "$CURRENT_VERSION" | cut -d. -f2)
  
  # Increment
  if [ "$MINOR" -lt 9 ]; then
    MINOR=$((MINOR + 1))  # 1.0 -> 1.1
  else
    MAJOR=$((MAJOR + 1))  # 1.9 -> 2.0
    MINOR=0
  fi
  
  APP_VERSION="$MAJOR.$MINOR"
else
  # First deployment
  APP_VERSION="1.0"
fi

# Save new version
echo "$APP_VERSION" > "$VERSION_FILE"
```

### 3. Version Application

The computed version is applied to:

#### A. Datadog Agent Tags
```yaml
# /etc/datadog-agent/datadog.yaml
tags:
  - service:hospital-app
  - version:$APP_VERSION    # Dynamic!
  - location:portal
```

#### B. APM Environment Variables
```ini
# /etc/systemd/system/hospital_app.service
[Service]
Environment="DD_SERVICE=hospital-app"
Environment="DD_ENV=hss"
Environment="DD_VERSION=$APP_VERSION"    # Dynamic!
Environment="DD_DBM_PROPAGATION_MODE=full"
```

#### C. Version Log
```bash
echo "$APP_VERSION" > /var/log/hospital-app-version.log
```

## Version Behavior

### First Deployment (New Instance)

```
Instance created → user_data runs
→ No version file exists
→ Version set to: 1.0
→ Version file created: /var/lib/hospital-app/version
```

### Instance Reboot

```
Instance rebooted → user_data runs again
→ Version file exists with: 1.0
→ Version incremented to: 1.1
→ Version file updated
```

### Multiple Reboots

```
Boot 1: 1.0 (first)
Boot 2: 1.1
Boot 3: 1.2
...
Boot 10: 1.9
Boot 11: 2.0
Boot 12: 2.1
...
```

### Instance Replacement

```
Old instance: version 2.5
→ Instance terminated
→ New instance created
→ Version resets to: 1.0
```

## Simulating Releases

### Method 1: EC2 Instance Reboot

Reboots trigger user_data re-run:

```bash
# Via AWS CLI
aws ec2 reboot-instances --instance-ids <app-server-instance-id>

# Via Console
EC2 Dashboard → Select instance → Instance state → Reboot
```

**Note**: Requires `user_data_replace_on_change = true` in Terraform.

### Method 2: Terraform Taint + Apply

Force instance recreation:

```bash
terraform taint aws_instance.app_server
terraform apply
```

This will:
- Destroy the current app server
- Create a new one
- Reset version to 1.0
- Then increment on subsequent reboots

### Method 3: Manual SSH Version Update

For testing without reboot:

```bash
ssh -i bastion-key.pem ec2-user@<bastion-ip>
ssh ec2-user@<app-server-private-ip>

# Read current version
cat /var/lib/hospital-app/version

# Manually set version
echo "1.5" > /var/lib/hospital-app/version

# Update Datadog tags
sudo sed -i 's/version:.*$/version:1.5/' /etc/datadog-agent/datadog.yaml
sudo systemctl restart datadog-agent

# Update APM version
sudo sed -i 's/DD_VERSION=.*$/DD_VERSION=1.5/' /etc/systemd/system/hospital_app.service
sudo systemctl daemon-reload
sudo systemctl restart hospital_app
```

## Datadog Benefits

### 1. Deployment Tracking

Datadog automatically detects version changes and creates deployment markers:

- APM Service page shows deployment timeline
- Correlate performance changes with versions
- Compare error rates before/after deployment

### 2. Version Filtering

Filter telemetry by version:

```
service:hospital-app AND version:1.5
```

View metrics, traces, logs for specific version.

### 3. Version Comparison

Compare two versions side-by-side:

- Request rate: v1.5 vs v1.6
- Error rate: v1.5 vs v1.6
- Response time: v1.5 vs v1.6

### 4. Deployment Events

Datadog Service Catalog shows:

- When each version was deployed
- How long each version ran
- Performance metrics per version

### 5. Rollback Detection

If version goes backward (e.g., 2.0 → 1.9), Datadog detects as rollback.

## Monitoring Version Changes

### Check Current Version

#### Via User Data Log
```bash
ssh to app server
tail -n 50 /var/log/user-data.log | grep "version"
```

Output:
```
=== Release Version: 1.3 ===
=== Deployed hospital-app version: 1.3 ===
```

#### Via Version File
```bash
cat /var/lib/hospital-app/version
```

#### Via Version Log
```bash
cat /var/log/hospital-app-version.log
```

#### Via Datadog Agent
```bash
sudo datadog-agent config | grep version
```

#### Via Datadog UI
Infrastructure → Hosts → Select app server → Tags → Look for `version:X.Y`

### Version History

Since versions persist in `/var/lib/hospital-app/version`, you can track version progression:

```bash
# Check file modification time
ls -l /var/lib/hospital-app/version

# Check user-data log for all version changes
grep "Release Version" /var/log/user-data.log
```

## Important Notes

### ⚠️ Instance Replacement Resets Version

Creating a new EC2 instance starts version at 1.0. The version counter is **not** maintained across instance replacements, only across reboots of the same instance.

### ⚠️ Datadog Tag Updates

After version change:
- Datadog agent is restarted (tags updated)
- Flask app service is restarted (APM version updated)
- Changes visible in Datadog within 1-2 minutes

### ⚠️ Version Persistence

The version file is stored in `/var/lib/`, which persists across reboots but NOT across instance replacements. For production, consider:
- Using AWS SSM Parameter Store for version tracking
- Using DynamoDB for version state
- Using S3 for version file backup

## Use Cases

### 1. Deployment Simulation

Simulate rolling out new versions:
```bash
# Deploy v1.0
terraform apply

# Reboot to simulate v1.1 release
aws ec2 reboot-instances --instance-ids <app-id>

# Wait 5 minutes, reboot to simulate v1.2
aws ec2 reboot-instances --instance-ids <app-id>
```

### 2. Canary Deployment Testing

Test Datadog's version-based monitoring:
- Deploy v1.5
- Generate some traffic
- Deploy v1.6 (via reboot)
- Compare metrics in Datadog

### 3. Rollback Scenario

Simulate a rollback:
```bash
# Currently on v1.5
# Manually set back to v1.4
echo "1.4" > /var/lib/hospital-app/version
# Restart services
# Datadog shows rollback event
```

### 4. A/B Testing

Compare two versions running side-by-side (requires multiple app instances):
- Instance 1: v1.5
- Instance 2: v1.6
- Load balancer distributes traffic
- Datadog compares performance

## Configuration Files Modified

1. **main.tf** - App Server `user_data`:
   - Added version counter logic
   - Dynamic version in datadog.yaml tags
   - Dynamic version in systemd environment

2. **systemd service file**:
   - `DD_VERSION=APP_VERSION_PLACEHOLDER` (replaced dynamically)

3. **Version persistence**:
   - `/var/lib/hospital-app/version` (stores current version)
   - `/var/log/hospital-app-version.log` (logs version at boot)

## Troubleshooting

### Version Not Incrementing

**Check**: Is `user_data_replace_on_change = true`?

```terraform
resource "aws_instance" "app_server" {
  user_data_replace_on_change = true  # Required!
}
```

### Version Stuck at 1.0

**Cause**: Version file not being read/written correctly.

**Solution**: Check user-data log:
```bash
grep -A 20 "Version Management" /var/log/user-data.log
```

### Version Not Visible in Datadog

**Cause**: Agent not restarted after tag update.

**Solution**: Manually restart:
```bash
sudo systemctl restart datadog-agent
```

## Future Enhancements

Potential improvements:

1. **Semantic Versioning**: Expand to MAJOR.MINOR.PATCH (e.g., 1.2.3)
2. **Git Integration**: Pull version from git tags
3. **API-Driven Versioning**: Fetch version from external API
4. **Version Metadata**: Store deployment timestamp, deployer, changelog
5. **Persistent Version Store**: Use AWS SSM/S3 to maintain version across instance replacements

---

**Implementation Date**: October 25, 2025  
**Service**: hospital-app  
**Initial Version**: 1.0  
**Increment Pattern**: +0.1 per restart (1.0 → 1.1 → ... → 1.9 → 2.0)  
**Status**: ✅ Active

