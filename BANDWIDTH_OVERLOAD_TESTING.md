# Network Bandwidth Overload Testing - Quick Guide

## 🔥 What's New: Scenario 5

In addition to complete outage scenarios (1-4), you can now simulate **network congestion** and **bandwidth saturation** to test performance degradation.

## 🎯 Why This Matters

Unlike complete outages, bandwidth saturation causes:
- ✅ **Application still works** (doesn't fail completely)
- ⚠️  **Severe performance degradation** (10-100x slower)
- ⚠️  **Packet loss** (buffers overflow)
- ⚠️  **High latency** (queuing delays)
- ⚠️  **Poor user experience** (slow but functional)

This is more realistic for scenarios like:
- **DDoS attacks** - Overwhelming the network with traffic
- **Traffic spikes** - Peak usage during busy hours
- **Bandwidth exhaustion** - TGW limits reached
- **"Death by a thousand cuts"** - Many small connections adding up

## 🚀 Quick Start

```bash
# Interactive menu
./simulate_tgw_outage.sh
# Choose option 5

# Or direct command
./simulate_tgw_outage.sh --scenario5
```

## 🛠️ Three Methods

### Method 1: iperf3 (RECOMMENDED) ⭐
**Best for:** Realistic bandwidth saturation, precise control

```bash
./simulate_tgw_outage.sh --scenario5
# Choose option 1
```

**What it does:**
- Installs iperf3 on all instances
- Starts iperf3 servers on web/app (ports 5201-5202)
- Launches 8 parallel streams from each hospital
- Generates ~1.6 Gbps total traffic
- Runs for 5 minutes (configurable)

**Pros:**
- Industry-standard tool
- Precise bandwidth control
- Sustained traffic generation
- Realistic network saturation

**Cons:**
- Requires iperf3 ports open (may need to adjust security groups)
- Takes 30-60 seconds to install

### Method 2: HTTP Flood
**Best for:** Application-level load testing

```bash
./simulate_tgw_outage.sh --scenario5
# Choose option 2
# Enter: 50 (parallel requests per hospital)
```

**What it does:**
- Creates flood scripts on hospital clients
- Launches 50+ parallel curl loops
- Each loop continuously requests `/patients` endpoint
- Generates realistic HTTP traffic

**Pros:**
- No additional ports needed
- Tests application behavior under load
- Realistic traffic patterns
- Easy to adjust intensity

**Cons:**
- Bandwidth depends on response sizes
- Higher CPU usage on clients
- May not fully saturate network

### Method 3: Ping Flood
**Best for:** Simple network stress testing

```bash
./simulate_tgw_outage.sh --scenario5
# Choose option 3
```

**What it does:**
- Launches ping flood with large packets (1400 bytes)
- Sends continuous ICMP traffic
- Tests network at ICMP layer

**Pros:**
- Simplest method
- No dependencies
- Already allowed by security groups

**Cons:**
- Lower bandwidth than iperf3
- ICMP may be rate-limited
- Less realistic for application testing

## 📊 What to Monitor

### Before Starting Flood
```bash
# Check baseline response time
CAMPUS_IP=$(terraform output -json hospital_campus | jq -r '.client_public_ip')
WEB_IP=$(terraform output -json web_server | jq -r '.private_ip')

ssh ec2-user@$CAMPUS_IP
curl -w "\nTime: %{time_total}s\n" http://$WEB_IP/health

# Expected: ~0.050s (50ms)
```

### During Flood
```bash
# Check degraded response time
curl -w "\nTime: %{time_total}s\n" http://$WEB_IP/health

# Expected: ~2-10s (2000-10000ms) - 40-200x slower!
```

### In Datadog

**Synthetic Test Metrics:**
```
BEFORE FLOOD:
  Response Time: 50-100ms
  Packet Loss:   0%
  Latency:       <10ms
  Status:        ✅ PASS

DURING FLOOD:
  Response Time: 2000-10000ms (20-100x increase)
  Packet Loss:   5-30%
  Latency:       500-2000ms
  Status:        ⚠️ SLOW (or ❌ TIMEOUT if too slow)
```

**Network Metrics:**
- Bandwidth usage: Near saturation
- Concurrent connections: Very high
- Packet loss: Increased
- Retransmissions: Increased

## 🛑 Stopping the Flood

```bash
# Stop all flood processes
./simulate_tgw_outage.sh --stop-flood

# Or interactive
./simulate_tgw_outage.sh
# Choose 's'
```

This kills:
- All iperf3 clients/servers
- All HTTP flood scripts
- All ping flood processes

**Recovery time:** Immediate (within seconds)

## 🎯 Use Cases

| Use Case | Method | Duration | Intensity |
|----------|--------|----------|-----------|
| **Demo performance degradation** | HTTP Flood | 2-3 mins | 30-50 requests |
| **Test TGW capacity** | iperf3 | 5-10 mins | 800 Mbps/hospital |
| **Simulate DDoS** | iperf3 | 10-30 mins | Max bandwidth |
| **Load test application** | HTTP Flood | 5-15 mins | 50-100 requests |
| **Quick network stress** | Ping Flood | 1-2 mins | Default |

## 🔒 Security Group Notes

**iperf3 requires additional ports:**
- Port 5201 (web server)
- Port 5202 (app server)

If security groups block these, you'll see connection errors.

**Quick fix:**
```bash
# Allow iperf3 ports temporarily
WEB_SG=$(terraform state show aws_security_group.web | grep "^id " | awk '{print $3}' | tr -d '"')
APP_SG=$(terraform state show aws_security_group.app | grep "^id " | awk '{print $3}' | tr -d '"')

aws ec2 authorize-security-group-ingress \
    --group-id $WEB_SG \
    --ip-permissions IpProtocol=tcp,FromPort=5201,ToPort=5201,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'

aws ec2 authorize-security-group-ingress \
    --group-id $APP_SG \
    --ip-permissions IpProtocol=tcp,FromPort=5202,ToPort=5202,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'

# After testing, remove
aws ec2 revoke-security-group-ingress \
    --group-id $WEB_SG \
    --ip-permissions IpProtocol=tcp,FromPort=5201,ToPort=5201,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'

aws ec2 revoke-security-group-ingress \
    --group-id $APP_SG \
    --ip-permissions IpProtocol=tcp,FromPort=5202,ToPort=5202,IpRanges='[{CidrIp=10.201.0.0/16},{CidrIp=10.202.0.0/16}]'
```

**Alternative:** Use Method 2 (HTTP Flood) which doesn't need extra ports.

## 📈 Comparison: Outage vs Degradation

| Aspect | Outage (Scenarios 1-4) | Bandwidth Overload (Scenario 5) |
|--------|----------------------|--------------------------------|
| **Application** | ❌ Completely broken | ⚠️ Slow but works |
| **Response Time** | Timeout (no response) | 10-100x slower |
| **User Experience** | Can't access at all | Very frustrated |
| **Monitoring Alert** | CRITICAL - down | WARNING - degraded |
| **Real-world Parallel** | Router failure | DDoS attack |
| **Fix** | Restore routing | Add capacity / stop attack |

## 🧪 Testing Workflow Example

```bash
# 1. Check baseline
./deploy.sh --status
./simulate_tgw_outage.sh --test

# 2. Open Datadog in browser
# Navigate to Synthetic Tests page

# 3. Start bandwidth flood
./simulate_tgw_outage.sh --scenario5
# Choose method 1 (iperf3)

# 4. Watch Datadog metrics in real-time
#    - Response times increase
#    - Latency spikes
#    - Packet loss appears

# 5. Test from hospital client
CAMPUS_IP=$(terraform output -json hospital_campus | jq -r '.client_public_ip')
ssh ec2-user@$CAMPUS_IP
time curl http://<WEB_IP>/health
# Notice the slow response

# 6. Let it run for 2-5 minutes
# Monitor Datadog dashboards

# 7. Stop the flood
./simulate_tgw_outage.sh --stop-flood

# 8. Watch recovery in Datadog
# Metrics should return to normal within 30-60 seconds
```

## 💡 Tips

1. **Start with HTTP flood** (Method 2) - No setup needed, works immediately
2. **Use iperf3 for serious testing** - More realistic, better control
3. **Monitor CPU on hospital instances** - High CPU = reduce parallel count
4. **Check security groups first** - Saves troubleshooting time
5. **Let it run for 2-5 minutes** - Gives monitoring time to react
6. **Watch Datadog in real-time** - Most interesting during active flood

## 🎓 Learning Objectives

This scenario teaches:
- **How to distinguish** between outage and degradation
- **Performance monitoring** - Response time vs availability
- **Capacity planning** - When do you hit limits?
- **User impact** - Slow is often worse than down
- **Alert tuning** - When to page vs when to monitor

## 📚 Full Documentation

See [TGW_OUTAGE_SCENARIOS.md](TGW_OUTAGE_SCENARIOS.md) for:
- Detailed technical explanations
- Advanced scenarios
- Troubleshooting guide
- Expected Datadog metrics

---

## ⚡ Quick Commands

```bash
# Start flood (interactive)
./simulate_tgw_outage.sh

# Start iperf3 flood (direct)
./simulate_tgw_outage.sh --scenario5  # then choose 1

# Start HTTP flood (direct)  
./simulate_tgw_outage.sh --scenario5  # then choose 2

# Stop flood
./simulate_tgw_outage.sh --stop-flood

# Check connectivity
./simulate_tgw_outage.sh --test

# Monitor from hospital
./deploy.sh --check
```

Happy load testing! 🚀

