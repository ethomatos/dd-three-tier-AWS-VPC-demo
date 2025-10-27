# Transit Gateway Outage Simulation Guide

This guide provides multiple methods to simulate Transit Gateway (TGW) failures for testing your monitoring, alerting, and synthetic tests.

## 🎯 Overview

Your infrastructure has:
- **Main VPC** (10.0.0.0/16) - Hosts web/app/db servers
- **Hospital Campus VPC** (10.201.0.0/16) - Simulates hospital location 1
- **Hospital Clinic VPC** (10.202.0.0/16) - Simulates hospital location 2
- **Transit Gateway** - Connects all VPCs together

All hospital clients access the main VPC through the Transit Gateway. When TGW fails, hospital users can't reach your application.

---

## 🚀 Quick Start

### Interactive Mode
```bash
./simulate_tgw_outage.sh
```

### Command Line Mode
```bash
# Scenario 1: Remove routes
./simulate_tgw_outage.sh --scenario1

# Restore
./simulate_tgw_outage.sh --restore-routes

# Test connectivity
./simulate_tgw_outage.sh --test
```

---

## 📊 Outage Scenarios

### Scenario 1: Remove TGW Routes from Hospital VPCs
**Severity:** ⚠️ Medium  
**Restore Difficulty:** ✅ Easy  
**Real-world analogy:** Routing misconfiguration, route table corruption

**What it does:**
- Removes TGW routes (10.0.0.0/16) from hospital route tables
- Hospital clients have no route to reach the main VPC
- TGW itself is still running, but routing is broken

**Impact:**
```
Hospital Campus → Main VPC:    ❌ BROKEN
Hospital Clinic → Main VPC:    ❌ BROKEN
Main VPC → Hospital Campus:    ✅ Works (but no return path)
Synthetic Tests:               ❌ FAIL
Network Path Monitoring:       ❌ Shows "No route to host"
```

**Datadog Alerts Triggered:**
- ✅ ICMP Synthetic Test failure
- ✅ HTTP Synthetic Test failures
- ✅ Browser Test failure
- ✅ Network Path shows routing failure

**Run it:**
```bash
./simulate_tgw_outage.sh --scenario1
```

**Restore:**
```bash
./simulate_tgw_outage.sh --restore-routes
# OR
terraform apply
```

**Manual AWS CLI (if you prefer):**
```bash
# Get route table IDs
CAMPUS_RT_ID=$(terraform state show aws_route_table.hospital_campus_private | grep "^id " | awk '{print $3}' | tr -d '"')
CLINIC_RT_ID=$(terraform state show aws_route_table.hospital_clinic_private | grep "^id " | awk '{print $3}' | tr -d '"')

# Remove routes
aws ec2 delete-route --route-table-id $CAMPUS_RT_ID --destination-cidr-block 10.0.0.0/16
aws ec2 delete-route --route-table-id $CLINIC_RT_ID --destination-cidr-block 10.0.0.0/16

# Restore with Terraform
terraform apply
```

---

### Scenario 2: Isolate Main VPC from Hospital VPCs
**Severity:** ⚠️ Medium  
**Restore Difficulty:** ✅ Easy  
**Real-world analogy:** Asymmetric routing, firewall rules blocking return traffic

**What it does:**
- Removes routes to hospital VPCs (10.201.0.0/16, 10.202.0.0/16) from main VPC
- Hospital clients can send traffic TO main VPC
- Main VPC cannot send traffic BACK to hospitals
- Creates asymmetric routing failure

**Impact:**
```
Hospital Campus → Main VPC:    ⚠️  Packets sent, but no response
Main VPC → Hospital Campus:    ❌ BROKEN (no route)
Synthetic Tests:               ❌ FAIL (timeout)
Network Path:                  ⚠️  Shows path exists but timeout
```

**This simulates:**
- TGW route table propagation failures
- Firewall rules blocking one direction
- BGP routing asymmetry

**Run it:**
```bash
./simulate_tgw_outage.sh --scenario2
```

**Restore:**
```bash
terraform apply
```

---

### Scenario 3: Delete TGW Attachments
**Severity:** 🔥 CRITICAL  
**Restore Difficulty:** ⚠️ Requires Terraform Apply  
**Real-world analogy:** TGW attachment failure, VPC detachment, hardware failure

**What it does:**
- **DELETES** the TGW VPC attachments
- Completely disconnects VPCs from the Transit Gateway
- Most disruptive scenario (simulates actual TGW failure)

**Impact:**
```
ALL TGW Connectivity:          ❌ COMPLETELY BROKEN
Hospital Campus → Main VPC:    ❌ BROKEN
Hospital Clinic → Main VPC:    ❌ BROKEN
Synthetic Tests:               ❌ FAIL IMMEDIATELY
Network Path:                  ❌ No path exists
```

**Datadog Alerts Triggered:**
- ✅ ALL synthetic tests fail
- ✅ Network Path shows complete outage
- ✅ Datadog monitors trigger
- ✅ PagerDuty alerts fire

**Run it:**
```bash
./simulate_tgw_outage.sh --scenario3
```

**⚠️ WARNING:** This requires `terraform apply` to restore (takes 2-3 minutes)

**Restore:**
```bash
terraform apply  # Recreates TGW attachments
```

**Manual AWS CLI:**
```bash
# Get attachment IDs
TGW_ATTACH_CAMPUS=$(terraform output -json hospital_campus | jq -r '.tgw_attachment_id')
TGW_ATTACH_CLINIC=$(terraform output -json hospital_clinic | jq -r '.tgw_attachment_id')

# Delete attachments
aws ec2 delete-transit-gateway-vpc-attachment --transit-gateway-attachment-id $TGW_ATTACH_CAMPUS
aws ec2 delete-transit-gateway-vpc-attachment --transit-gateway-attachment-id $TGW_ATTACH_CLINIC

# Restore
terraform apply
```

---

### Scenario 4: Blackhole Routes
**Severity:** ⚠️ Medium  
**Restore Difficulty:** ✅ Easy  
**Real-world analogy:** Route poisoning, incorrect more-specific routes

**What it does:**
- Adds a more specific route (/32) that points to a non-existent target
- More specific routes take precedence over the /16 TGW route
- Only affects traffic to specific IP (web server)
- Other destinations still work through TGW

**Impact:**
```
Hospital → Web Server (10.0.0.x):   ❌ BLACKHOLED
Hospital → Other Main VPC IPs:      ✅ Still work
Synthetic Tests to Web Server:      ❌ FAIL
Other Synthetic Tests:               ✅ May still pass
```

**This simulates:**
- Route poisoning attacks
- Incorrect static routes
- BGP prefix hijacking

**Run it:**
```bash
./simulate_tgw_outage.sh --scenario4
```

**Restore:**
```bash
./simulate_tgw_outage.sh --remove-blackhole
```

---

### Scenario 5: Network Bandwidth Overload/Congestion
**Severity:** ⚠️ Medium (Performance Degradation)  
**Restore Difficulty:** ✅ Easy (one command)  
**Real-world analogy:** TGW bandwidth saturation, DDoS attack, traffic spike during peak hours

**What it does:**
- Generates high-bandwidth traffic from hospital clients to main VPC
- Saturates network path to cause congestion
- Creates performance degradation rather than complete failure
- Simulates what happens when TGW bandwidth limits are reached

**Impact:**
```
Hospital Campus → Main VPC:    ⚠️  HIGH LATENCY (works but slow)
Hospital Clinic → Main VPC:    ⚠️  HIGH LATENCY (works but slow)
Synthetic Tests:               ⚠️  Increased response times / possible timeouts
Network Path Monitoring:       ⚠️  Shows path exists but degraded performance
Application:                   ⚠️  Slow/unresponsive but functional
```

**This simulates:**
- Transit Gateway bandwidth saturation (AWS TGW has 50 Gbps burst per attachment)
- DDoS attacks flooding the network
- Traffic spikes during peak usage hours
- Bandwidth exhaustion scenarios
- Application under heavy load

**Three Methods Available:**

#### Method 1: iperf3 Bandwidth Flooding (RECOMMENDED)
- **Best for:** Precise bandwidth control, realistic network saturation
- **Tool:** iperf3 (industry-standard network testing tool)
- **Bandwidth:** ~800 Mbps per hospital (configurable)
- **Control:** Precise bandwidth targeting, parallel streams

```bash
./simulate_tgw_outage.sh --scenario5
# Select option 1
```

**What happens:**
1. Installs iperf3 on all instances
2. Starts iperf3 servers on web/app servers (ports 5201, 5202)
3. Launches 8 parallel iperf3 clients from each hospital
4. Each client generates sustained bandwidth traffic
5. Total: ~1.6 Gbps of traffic across TGW

#### Method 2: HTTP Flood
- **Best for:** Application-level load testing
- **Tool:** curl in parallel loops
- **Bandwidth:** Variable (based on response sizes)
- **Control:** Number of parallel requests

```bash
./simulate_tgw_outage.sh --scenario5
# Select option 2
# Enter number of parallel requests: 50
```

**What happens:**
1. Creates HTTP flood script on hospital clients
2. Launches 50+ parallel curl processes per hospital
3. Each process continuously requests `/patients` and `/api/patients`
4. Generates realistic HTTP traffic patterns
5. Tests application performance under load

#### Method 3: Ping Flood
- **Best for:** Basic network stress testing
- **Tool:** ping with flood mode (-f)
- **Bandwidth:** Lower than iperf3 (ICMP packets)
- **Control:** Packet size (1400 bytes)

```bash
./simulate_tgw_outage.sh --scenario5
# Select option 3
```

**What happens:**
1. Launches ping flood with large packets (1400 bytes)
2. Sends continuous ICMP traffic
3. Less effective than iperf3 but simpler
4. Good for testing ICMP rate limits

**Run it:**
```bash
# Interactive mode
./simulate_tgw_outage.sh
# Choose option 5

# Direct command
./simulate_tgw_outage.sh --scenario5
```

**Monitor the impact:**
```bash
# From hospital client, check response times
CAMPUS_IP=$(terraform output -json hospital_campus | jq -r '.client_public_ip')
WEB_IP=$(terraform output -json web_server | jq -r '.private_ip')

ssh ec2-user@$CAMPUS_IP
# Inside hospital client:
curl -w "\nTime: %{time_total}s\n" http://$WEB_IP/health

# Normal: ~0.050s
# During flood: ~2-10s (or timeout)
```

**Datadog Monitoring During Flood:**
```
Synthetic Test Response Times:
  Before:  50-100ms
  During:  2000-10000ms (20-100x increase)
  
ICMP Test:
  Before:  <10ms latency, 0% packet loss
  During:  500-2000ms latency, 5-30% packet loss
  
HTTP Tests:
  Before:  Pass with <1s response
  During:  Pass with >3s response (or timeout)
  
Network Metrics:
  Bandwidth:    ↑ Saturated (near TGW limits)
  Connections:  ↑ High concurrent connections
  Packet Loss:  ↑ Increased due to buffer overflow
```

**Stop the flood:**
```bash
./simulate_tgw_outage.sh --stop-flood
# OR
./simulate_tgw_outage.sh
# Choose option 's'
```

**This will kill:**
- All iperf3 client processes on hospital instances
- All iperf3 server processes on web/app servers
- All HTTP flood scripts and curl processes
- All ping flood processes

**Expected recovery:** Immediate (within seconds)

**Security group requirements:**
- iperf3 requires ports 5201-5202 open (may need to temporarily allow)
- HTTP flood uses existing HTTP ports (80, 8000)
- Ping flood uses ICMP (already allowed)

**To allow iperf3 (if needed):**
```bash
# Get security group IDs
WEB_SG=$(terraform state show aws_security_group.web | grep "^id " | awk '{print $3}' | tr -d '"')
APP_SG=$(terraform state show aws_security_group.app | grep "^id " | awk '{print $3}' | tr -d '"')

# Temporarily allow iperf3 ports from hospital VPCs
aws ec2 authorize-security-group-ingress \
    --group-id $WEB_SG \
    --ip-permissions IpProtocol=tcp,FromPort=5201,ToPort=5201,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'

aws ec2 authorize-security-group-ingress \
    --group-id $APP_SG \
    --ip-permissions IpProtocol=tcp,FromPort=5202,ToPort=5202,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'

# After testing, remove the rules
aws ec2 revoke-security-group-ingress \
    --group-id $WEB_SG \
    --ip-permissions IpProtocol=tcp,FromPort=5201,ToPort=5201,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'

aws ec2 revoke-security-group-ingress \
    --group-id $APP_SG \
    --ip-permissions IpProtocol=tcp,FromPort=5202,ToPort=5202,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'
```

**Use Cases:**
- **Capacity Planning:** Test how application performs under high network load
- **Performance Testing:** Find breaking points and bottlenecks
- **Monitoring Validation:** Verify Datadog captures performance degradation
- **SLA Testing:** Measure impact on service level agreements
- **Incident Response:** Train team on performance degradation scenarios

**Comparison with other scenarios:**

| Aspect | Scenario 1-4 | Scenario 5 |
|--------|-------------|------------|
| **Failure Type** | Complete outage | Performance degradation |
| **Connectivity** | ❌ Broken | ⚠️ Slow but works |
| **Response Time** | Timeout | 10-100x slower |
| **Recovery** | Restore routes | Stop flood |
| **Real-world** | Routing failure | DDoS / Traffic spike |

---

## 🧪 Testing Your Outages

### 1. Before Causing Outage
```bash
# Check current status
./deploy.sh --status

# Test connectivity
./simulate_tgw_outage.sh --test

# Check Datadog synthetic tests
# Visit: https://app.datadoghq.com/synthetics/tests
```

### 2. Cause the Outage
```bash
# Run one of the scenarios
./simulate_tgw_outage.sh --scenario1
```

### 3. Monitor the Impact

**From Hospital Client (SSH):**
```bash
# Get hospital client IP
CAMPUS_IP=$(terraform output -json hospital_campus | jq -r '.client_public_ip')
WEB_IP=$(terraform output -json web_server | jq -r '.private_ip')

# SSH to hospital
ssh ec2-user@$CAMPUS_IP

# Test connectivity (should fail during outage)
ping $WEB_IP
curl http://$WEB_IP/health
traceroute $WEB_IP
```

**In Datadog:**
- Navigate to **Synthetic Monitoring** → **Tests**
- Watch tests fail in real-time
- Check **Network Path** visualization
- View triggered monitors/alerts

**From Deploy Script:**
```bash
# Check application from hospital
./deploy.sh --check
```

### 4. Restore Service
```bash
# Restore routes
./simulate_tgw_outage.sh --restore-routes

# OR full Terraform apply
terraform apply

# Verify restoration
./simulate_tgw_outage.sh --test
```

---

## 📈 Expected Monitoring Behavior

### During Outage

| Monitor Type | Expected Behavior |
|-------------|-------------------|
| **ICMP Synthetic Test** | ❌ FAIL - "100% packet loss" |
| **HTTP Health Endpoint** | ❌ FAIL - "Connection timeout" |
| **HTTP Stats Endpoint** | ❌ FAIL - "Connection timeout" |
| **HTTP Patients Endpoint** | ❌ FAIL - "Connection timeout" |
| **Browser Test** | ❌ FAIL - "Navigation timeout" |
| **Network Path** | ⚠️  "No route to host" or "Network unreachable" |
| **Datadog Agent** | ✅ Still reporting (has internet via NAT) |

### Alert Timeline

```
T+0s:   Outage begins
T+30s:  First synthetic test attempts fail
T+60s:  Synthetic tests officially marked as failed
T+90s:  Monitors trigger (min_failure_duration = 0)
T+120s: PagerDuty alert sent (if configured)
```

### After Restoration

```
T+0s:   Routes restored
T+30s:  First successful test
T+60s:  Monitors recover
T+90s:  PagerDuty resolved (if configured)
```

---

## 🔍 Advanced Scenarios

### Partial Outage (One Hospital Only)
```bash
# Only break Campus, leave Clinic working
CAMPUS_RT=$(terraform state show aws_route_table.hospital_campus_private | grep "^id " | awk '{print $3}' | tr -d '"')
aws ec2 delete-route --route-table-id $CAMPUS_RT --destination-cidr-block 10.0.0.0/16

# This tests:
# - Partial availability
# - min_location_failed = 1 monitor logic
```

### Intermittent Failure
```bash
# Break and restore in a loop
for i in {1..5}; do
    echo "Breaking connectivity..."
    ./simulate_tgw_outage.sh --scenario1
    sleep 120
    
    echo "Restoring connectivity..."
    ./simulate_tgw_outage.sh --restore-routes
    sleep 120
done

# This tests:
# - Flapping detection
# - Alert fatigue prevention
# - Recovery notifications
```

### Security Group Blocking (Alternative Method)
```bash
# Block traffic at security group level instead of routing
WEB_SG=$(terraform state show aws_security_group.web | grep "^id " | awk '{print $3}' | tr -d '"')

# Remove ingress rule allowing hospital traffic
aws ec2 revoke-security-group-ingress \
    --group-id $WEB_SG \
    --ip-permissions IpProtocol=-1,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'

# Restore
terraform apply
```

---

## 🛠️ Troubleshooting

### Script fails with "resource not found"
```bash
# Make sure infrastructure is deployed
terraform apply

# Make sure you're in the right directory
cd /path/to/server_monitoring
```

### Can't SSH to hospital instances
```bash
# Check instance IPs
./deploy.sh --status

# Verify SSH key
ssh-add -l

# Try with explicit key
ssh -i ~/.ssh/id_rsa ec2-user@<CAMPUS_IP>
```

### Routes won't restore
```bash
# Use Terraform to force recreation
terraform apply -replace=aws_route_table.hospital_campus_private
terraform apply -replace=aws_route_table.hospital_clinic_private
```

### Monitoring doesn't show outage
```bash
# Check if synthetic tests are deployed
terraform state list | grep datadog_synthetics_test

# Make sure you're in Phase 2
./deploy.sh --status

# View synthetic test results in Datadog UI
```

---

## 📚 Additional Resources

- [AWS Transit Gateway Documentation](https://docs.aws.amazon.com/vpc/latest/tgw/)
- [Datadog Network Path Monitoring](https://docs.datadoghq.com/network_monitoring/network_path/)
- [Datadog Synthetic Monitoring](https://docs.datadoghq.com/synthetics/)

---

## 🎯 Summary: Which Scenario to Use?

| Scenario | Use When | Severity | Ease of Restore |
|----------|----------|----------|-----------------|
| **Scenario 1** | Testing basic routing failures, demo purposes | Medium | ✅ Easy |
| **Scenario 2** | Testing asymmetric routing, advanced monitoring | Medium | ✅ Easy |
| **Scenario 3** | Testing complete TGW failure, disaster recovery | 🔥 Critical | ⚠️ Moderate |
| **Scenario 4** | Testing route poisoning, specific IP failures | Low-Medium | ✅ Easy |
| **Scenario 5** | Testing performance degradation, DDoS simulation, capacity planning | Medium | ✅ Easy |

**For demonstrations:** Use **Scenario 1** (safe, easy to restore, clear impact)  
**For testing failover:** Use **Scenario 3** (simulates real TGW failure)  
**For performance testing:** Use **Scenario 5** (tests degradation instead of outage)  
**For advanced scenarios:** Use **Scenario 2 or 4** (tests edge cases)

---

## ⚡ Quick Reference

```bash
# Interactive menu
./simulate_tgw_outage.sh

# Break connectivity (Scenario 1 - RECOMMENDED for demos)
./simulate_tgw_outage.sh --scenario1

# Cause bandwidth overload (Scenario 5 - performance testing)
./simulate_tgw_outage.sh --scenario5

# Restore
./simulate_tgw_outage.sh --restore-routes

# Stop bandwidth flood
./simulate_tgw_outage.sh --stop-flood

# Test if it's working
./simulate_tgw_outage.sh --test

# Check status
./deploy.sh --status

# View from hospital
./deploy.sh --check
```

Happy testing! 🚀

