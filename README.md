# 🏥 Hospital Cloud Migration Demo

**AWS Multi-VPC Infrastructure with 3-Tier Application and Transit Gateway**

Terraform project demonstrating a realistic hospital cloud migration with secure networking, internal-only application access, and multi-VPC connectivity.

---

## 🚀 Getting Started

### First Time Setup

**📋 Complete setup guide:** See **[SETUP.md](SETUP.md)** for detailed instructions.

**Quick setup:**
1. Configure AWS credentials
2. Create an EC2 key pair in AWS
3. Get Datadog API and App keys
4. Copy `terraform.tfvars.example` to `terraform.tfvars`
5. Fill in your credentials in `terraform.tfvars`
6. Run `./deploy.sh --deploy`

> **⚠️ Important:** Never commit `terraform.tfvars` or any files containing credentials to version control. These files are automatically ignored by `.gitignore`.

### Required Credentials

This project requires:
- **AWS Credentials** (Access Key ID + Secret Access Key)
- **AWS EC2 Key Pair** (for SSH access)
- **Datadog API Key** (for agent monitoring)
- **Datadog Application Key** (for Terraform provider)

All sensitive credentials should be placed in `terraform.tfvars` (not tracked by git).

---

## ⚡ Automated Deployment

No need to manage phases or uncomment code manually anymore!

```bash
# View help and options:
./deploy.sh

# Deploy everything:
./deploy.sh --deploy

# Check status:
./deploy.sh --status

# Test endpoints:
./deploy.sh --check
```

---

## 📋 Table of Contents

- [Architecture Overview](#architecture-overview)
- [Quick Start](#quick-start)
- [Security Model](#security-model)
- [Testing the Application](#testing-the-application)
- [Monitoring with Datadog](#monitoring-with-datadog)
- [Project Files](#project-files)
- [Troubleshooting](#troubleshooting)
- [Advanced Topics](#advanced-topics)

---

## 🏗️ Architecture Overview

### Infrastructure Components

**Main VPC (10.0.0.0/16)** - 3-Tier Application
```
┌─────────────────────────────────────────────────────────────┐
│  TIER 1: Web Server (Nginx)                                 │
│  - Public subnet with public IP (SSH only)                  │
│  - HTTP/HTTPS: INTERNAL ACCESS ONLY                         │
│  - Private IP: 10.0.0.23                                    │
├─────────────────────────────────────────────────────────────┤
│  TIER 2: App Server (Python/Flask)                          │
│  - Private subnet, no public IP                             │
│  - Hospital patient management API                          │
│  - Private IP: 10.0.10.x                                    │
├─────────────────────────────────────────────────────────────┤
│  TIER 3: Database (MySQL)                                   │
│  - Private subnet, no public IP                             │
│  - Patient database with sample data                        │
│  - Private IP: 10.0.20.x                                    │
├─────────────────────────────────────────────────────────────┤
│  BASTION: SSH Gateway                                       │
│  - Public subnet with public IP                             │
│  - Secure access point for management                       │
│  - Automated SSH key distribution                           │
└─────────────────────────────────────────────────────────────┘
```

**Hospital Campus VPC (10.201.0.0/16)**
- Client EC2 in public subnet with direct SSH access
- Connects to Main VPC via Transit Gateway
- Simulates hospital campus location accessing cloud app

**Hospital Clinic VPC (10.202.0.0/16)**
- Client EC2 in public subnet with direct SSH access
- Connects to Main VPC via Transit Gateway
- Simulates hospital clinic location accessing cloud app

### Network Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                      YOUR LAPTOP                             │
│                                                              │
│  SSH Access:                                                 │
│  ✅ Bastion (Main VPC)                                       │
│  ✅ Campus Client (Hospital Campus VPC)                      │
│  ✅ Clinic Client (Hospital Clinic VPC)                      │
│  ❌ Web/App/DB servers (bastion required)                    │
│  ❌ Web Application HTTP/HTTPS (internal only)               │
└────────────────┬──────────────────────┬─────────────────────┘
                 │                      │
                 ↓                      ↓
    ┌────────────────────┐   ┌────────────────────┐
    │  Hospital Campus   │   │  Hospital Clinic   │
    │  VPC (10.201/16)   │   │  VPC (10.202/16)   │
    │                    │   │                    │
    │  • Client EC2      │   │  • Client EC2      │
    │  • Public IP       │   │  • Public IP       │
    │  • NAT Gateway     │   │  • NAT Gateway     │
    └──────────┬─────────┘   └──────────┬─────────┘
               │                        │
               └────────┬───────────────┘
                        ↓
               ┌─────────────────┐
               │ TRANSIT GATEWAY │
               │  (Central Hub)  │
               └────────┬────────┘
                        ↓
           ┌────────────────────────┐
           │    Main VPC            │
           │    (10.0.0.0/16)       │
           │                        │
           │  ┌──────────────────┐  │
           │  │ Bastion (Public) │  │
           │  └──────────────────┘  │
           │  ┌──────────────────┐  │
           │  │ Web (Public)     │  │
           │  │ Internal Access  │  │
           │  └────────┬─────────┘  │
           │           │            │
           │  ┌────────▼─────────┐  │
           │  │ App (Private)    │  │
           │  └────────┬─────────┘  │
           │           │            │
           │  ┌────────▼─────────┐  │
           │  │ DB (Private)     │  │
           │  └──────────────────┘  │
           │                        │
           │  • Internal ALB        │
           │  • 3 NAT Gateways      │
           └────────────────────────┘
```

### Key Features

✅ **Internal-Only Web Access** - Application NOT exposed to public internet  
✅ **Multi-VPC Architecture** - 3 VPCs connected via Transit Gateway  
✅ **Zero-Trust Security** - VPC-restricted traffic, bastion-only SSH  
✅ **Automated SSH Keys** - Terraform-managed keys for internal access  
✅ **Production-Grade** - NAT Gateways, private subnets, security groups  
✅ **Monitoring Ready** - Datadog agents on all instances  
✅ **HIPAA-Aligned** - Secure architecture for healthcare workloads

---

## 🚀 Quick Start

### Prerequisites

```bash
# Install Terraform
brew install terraform

# Configure AWS CLI
aws configure

# Verify AWS access
aws sts get-caller-identity

# Ensure you have your SSH key
ls -l ~/.ssh/my_key_pair.pem
```

### Deploy Infrastructure

```bash
# 1. Initialize Terraform
terraform init

# 2. Review planned changes (with refresh to detect current IP)
terraform plan -refresh=true -out=tfplan

# 3. Deploy (takes ~5-8 minutes)
terraform apply "tfplan"

# 4. Get deployment info
terraform output -json | jq .
```

### Quick Verification

```bash
# Automated verification of entire architecture
./verify_architecture.sh

# Automated application testing from all access points
./run_application_check.sh
```

---

## 🔒 Security Model

### Access Control

#### ✅ ALLOWED Access Paths

**SSH Access:**
- Your Laptop → Bastion (via public IP)
- Your Laptop → Hospital Clients (via public IP)
- Bastion → Web/App/DB servers (via internal SSH keys)

**HTTP/HTTPS Application Access:**
- Bastion → Web Server (10.0.0.23)
- Campus Client → Web Server (via Transit Gateway)
- Clinic Client → Web Server (via Transit Gateway)
- Internal ALB → Web Server (via security group)
- Main VPC instances (10.0.0.0/16) → Web Server

#### ❌ BLOCKED Access Paths

- Your Laptop → Web Server Public IP (intentionally blocked)
- Public Internet → Web Application (intentionally blocked)
- Direct SSH to Web/App/DB servers (must use bastion)

### Security Groups

| Server | Allows SSH From | Allows HTTP/HTTPS From |
|--------|----------------|------------------------|
| Bastion | Your laptop IP | N/A |
| Web | Public subnets (bastion) | Main VPC, Hospital VPCs, ALB |
| App | Public subnets (bastion) | Main VPC only |
| DB | Public subnets (bastion) | Main VPC only |
| Hospital Clients | Your laptop IP | N/A |

### Compliance & Standards

This architecture aligns with:
- ✅ **Zero Trust Architecture** - No implicit trust, explicit verification
- ✅ **Principle of Least Privilege** - Minimum necessary access
- ✅ **Defense in Depth** - Multiple security layers
- ✅ **Network Segmentation** - VPC-based isolation
- ✅ **HIPAA Compliance** - Protected Health Information (PHI) isolation
- ✅ **SOC 2** - Security controls for sensitive data

---

## 🧪 Testing the Application

**⚠️ IMPORTANT:** Web application is configured for **INTERNAL ACCESS ONLY**. Direct access from your laptop to the web server's public IP will timeout (by design).

### Option 1: Automated Testing (Recommended)

```bash
# Comprehensive tests from all access points
# Tests bastion, campus client, and clinic client
./run_application_check.sh
```

This script:
- Handles SSH agent for passphrase-protected keys
- Tests from bastion (internal VPC access)
- Tests from hospital campus client (via TGW)
- Tests from hospital clinic client (via TGW)
- Checks service status on all servers

### Option 2: Manual Testing from Bastion

```bash
# Get bastion IP and SSH
BASTION_IP=$(terraform output -json | jq -r '.bastion_server.value.public_ip')
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$BASTION_IP

# Test application endpoints (use private IP)
curl http://10.0.0.23/                   # Root - shows DB connectivity
curl http://10.0.0.23/api/health         # Health check
curl http://10.0.0.23/api/patients       # List all patients
curl http://10.0.0.23/api/patients/1     # Get specific patient
curl http://10.0.0.23/api/db/status      # Database connection status

# Check internal services
ssh web "curl http://localhost/"                      # Nginx locally
ssh app "curl http://localhost:8000/api/health"       # Flask locally
ssh db "sudo systemctl status mysqld"                 # MySQL status
```

### Option 3: Test from Hospital Clients (via Transit Gateway)

```bash
# SSH to hospital campus client
CAMPUS_IP=$(terraform output -json | jq -r '.hospital_campus.value.client_public_ip')
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$CAMPUS_IP

# Test via Transit Gateway
ping -c 3 10.0.0.23                      # Test network path
curl http://10.0.0.23/api/health         # Test connectivity
curl http://10.0.0.23/api/patients       # Test application

# Same from clinic client
CLINIC_IP=$(terraform output -json | jq -r '.hospital_clinic.value.client_public_ip')
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$CLINIC_IP
curl http://10.0.0.23/api/patients
```

### API Endpoints

| Endpoint | Description | Returns |
|----------|-------------|---------|
| `GET /` | Root page | 3-tier status, patient count, DB confirmation |
| `GET /api/health` | Health check | All tiers status, DB latency |
| `GET /api/patients` | List patients | All patient records from database |
| `GET /api/patients/<id>` | Get patient | Specific patient record |
| `GET /api/db/status` | Database status | Connection info, tables, row counts |

---

## 📊 Monitoring with Datadog

### Datadog Agents

All EC2 instances have Datadog agents pre-installed with custom tags:

**Tags:**
- `env:hss` - Environment identifier
- `availability:true` - Availability monitoring
- `performance:true` - Performance monitoring
- `ddmonitor:true` - General monitoring flag
- `location:campus` or `location:clinic` - Hospital location tags

### Datadog Synthetic Monitoring ✅ DEPLOYED

**Private Location Workers** run as Docker containers on t3.small Hospital instances:

**Private Locations:**
- **Hospital Campus:** `pl:hospital-campus-1769233daf09ccaf14d7fa0c0f1920f3`
- **Hospital Clinic:** `pl:hospital-clinic-841f4f9a9653bb9babef1953903cab63`

**How It Works:**
1. Terraform creates Private Locations via Datadog API
2. Configuration JSON (with encryption keys) written to: `/opt/datadog-synthetic/worker-config.json`
3. Docker container mounts config at: `/etc/datadog/synthetics-check-runner.json`
4. Worker connects to Datadog and polls for tests to run
5. Results sent back to Datadog for dashboards and alerts

**What This Enables:**
- ✅ Monitor internal applications from actual user locations
- ✅ Test 3-tier application end-to-end through Transit Gateway
- ✅ Create synthetic HTTP/API tests from Hospital VPCs
- ✅ Compare performance: Campus vs Clinic
- ✅ Alert on availability and performance degradation
- ✅ Track SLA uptime per location

**View Private Locations in Datadog:**
[Synthetic Monitoring → Settings → Private Locations](https://app.datadoghq.com/synthetics/settings/private-locations)

### Simulate Transit Gateway Outages 🔥

Test your monitoring and alerting by simulating real TGW failures:

```bash
# Interactive menu with 4 outage scenarios
./simulate_tgw_outage.sh

# Quick test - remove TGW routes (easiest to restore)
./simulate_tgw_outage.sh --scenario1

# Restore connectivity
./simulate_tgw_outage.sh --restore-routes

# Test if connectivity works
./simulate_tgw_outage.sh --test
```

**Available Scenarios:**
1. **Remove TGW Routes** - Simulates routing misconfiguration (easy restore)
2. **Isolate Main VPC** - Simulates asymmetric routing failure
3. **Delete TGW Attachments** - Simulates complete TGW failure (requires `terraform apply`)
4. **Blackhole Routes** - Simulates route poisoning attack
5. **Bandwidth Overload** 🔥 - Simulates TGW congestion/DDoS (performance degradation)

**Expected Results During Outage (Scenarios 1-4):**
- ❌ All synthetic tests fail
- ❌ Network Path monitoring shows routing failure
- ❌ Hospital clients can't reach application
- ✅ Datadog monitors trigger alerts
- ✅ PagerDuty notifications sent (if configured)

**Expected Results During Bandwidth Overload (Scenario 5):**
- ⚠️  Synthetic tests show 20-100x increased response times
- ⚠️  Network Path shows high latency (500-2000ms)
- ⚠️  Hospital clients experience slow/degraded service
- ⚠️  Possible packet loss (5-30%)
- ✅ Application still functional but sluggish

**📚 See [TGW_OUTAGE_SCENARIOS.md](TGW_OUTAGE_SCENARIOS.md) for detailed documentation.**

### Check Datadog Status

```bash
# SSH to bastion
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$BASTION_IP

# Check agent status on each server
ssh web "sudo datadog-agent status"
ssh app "sudo datadog-agent status"
ssh db "sudo datadog-agent status"

# View Datadog logs
ssh web "sudo tail -f /var/log/datadog/agent.log"
```

### Check Synthetic Workers

```bash
# Automated verification (recommended)
./verify_synthetic_workers.sh

# Get current IPs
CAMPUS_IP=$(terraform output -json | jq -r '.hospital_campus.value.client_public_ip')
CLINIC_IP=$(terraform output -json | jq -r '.hospital_clinic.value.client_public_ip')

# Manual checks on Hospital Campus
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$CAMPUS_IP
sudo docker ps  # Should show datadog-synthetics-worker
sudo docker logs datadog-synthetics-worker
sudo systemctl status datadog-synthetic-worker

# Manual checks on Hospital Clinic
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$CLINIC_IP
sudo docker ps
sudo docker logs datadog-synthetics-worker
sudo systemctl status datadog-synthetic-worker
```

### What's Monitored

**Infrastructure Metrics:**
- ✅ System metrics (CPU, memory, disk, network)
- ✅ Service status (Nginx, Flask, MySQL)
- ✅ Application logs (via systemd-journal group)
- ✅ APM traces (Python instrumentation enabled)
- ✅ Custom tags for filtering and alerting

**Synthetic Monitoring:**
- ✅ Application availability from user locations
- ✅ End-to-end response times through Transit Gateway
- ✅ Multi-step API transaction testing
- ✅ Database connectivity validation
- ✅ Performance comparison across locations

### Creating Synthetic Tests

See full details in: **[DATADOG_SYNTHETIC_SUCCESS.md](./DATADOG_SYNTHETIC_SUCCESS.md)**

**Quick Example:**
1. Go to [Datadog → Synthetic Monitoring → New Test](https://app.datadoghq.com/synthetics/create)
2. Choose "HTTP Test" or "API Test"
3. Configure test:
   - URL: `http://10.0.0.24/api/health` (web server private IP)
   - Method: GET
   - Assertions: Response code is 200, Response time < 500ms
4. Select **Private Location**: "Hospital Campus" or "Hospital Clinic"
5. Set frequency (every 5 minutes recommended)
6. Configure alerts (notify on failures)
7. Save and monitor!

**Recommended Tests:**
- Health check: `http://10.0.0.24/api/health`
- Patient list: `http://10.0.0.24/api/patients`
- DB status: `http://10.0.0.24/api/db/status`
- Root page: `http://10.0.0.24/`

**Note:** Datadog configuration requires `datadog_api_key`, `datadog_app_key`, and `datadog_site` in `terraform.tfvars`.

---

## 📁 Project Files

```
.
├── main.tf                          # Main VPC infrastructure (3-tier app)
├── hospital_vpcs.tf                 # Hospital Campus & Clinic VPCs + Synthetic Workers
├── datadog_synthetic.tf             # Datadog Synthetic Private Locations
├── variables.tf                     # Input variables
├── outputs.tf                       # Output values
├── terraform.tfvars                 # Variable values (API keys, etc.)
├── .gitignore                       # Git ignore rules
│
├── README.md                        # This file - comprehensive project guide
├── 3TIER_APPLICATION_GUIDE.md       # 3-tier app details and demo script
├── DATADOG_SYNTHETIC_SUCCESS.md     # Synthetic monitoring deployment (COMPLETE)
│
├── verify_architecture.sh           # Automated infrastructure verification
├── verify_synthetic_workers.sh      # Check Datadog synthetic workers
└── run_application_check.sh         # Application testing (handles SSH)
```

### File Descriptions

**Infrastructure (Terraform):**
- `main.tf` - Main VPC, 3-tier application (Nginx/Flask/MySQL), bastion, ALB, Transit Gateway
- `hospital_vpcs.tf` - Hospital Campus & Clinic VPCs with t3.small clients, Docker, Datadog Synthetic Workers
- `datadog_synthetic.tf` - Datadog Private Location resources (created via Datadog API)

**Configuration:**
- `variables.tf` - All input variables (CIDR blocks, instance types, Datadog API/App keys)
- `outputs.tf` - Deployment outputs (IPs, IDs, connection info, Private Location IDs)
- `terraform.tfvars` - Your values (API keys, region, home IP) - **NOT COMMITTED**

**Verification Scripts:**
- `verify_architecture.sh` - Comprehensive infrastructure check (EC2, VPCs, TGW, routes, security groups)
- `verify_synthetic_workers.sh` - Datadog synthetic workers status (Docker containers, services, logs)
- `run_application_check.sh` - Application testing from all access points (handles SSH agent)

**Documentation:**
- `README.md` - **This file** - Complete project guide and reference
- `3TIER_APPLICATION_GUIDE.md` - 3-tier application details, endpoints, demo script
- `DATADOG_SYNTHETIC_SUCCESS.md` - Synthetic monitoring deployment guide (troubleshooting, usage)

---

## 🔧 Troubleshooting

### Common Issues

#### "Cannot access web server from my laptop"
**This is expected behavior.** Web application is internal-only.
- ✅ Access via bastion: `ssh bastion` then `curl http://10.0.0.23`
- ✅ Access via hospital clients: `ssh campus` then `curl http://10.0.0.23`

#### "SSH connection to bastion times out"
**Check your public IP:**
```bash
# Get your current public IP
curl -s ifconfig.me

# Update variables.tf with your IP
my_ip = "YOUR_IP/32"

# Apply changes
terraform apply
```

#### "Cannot SSH from bastion to web/app/db servers"
**Check bastion SSH setup:**
```bash
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$BASTION_IP
ls -la ~/.ssh/
cat ~/.ssh/config

# Test shortcuts
ssh web
ssh app
ssh db
```

#### "Datadog agent not running"
```bash
# Check agent status
sudo systemctl status datadog-agent

# Restart agent
sudo systemctl restart datadog-agent

# Check logs
sudo tail -f /var/log/datadog/agent.log
```

#### "Hospital clients cannot reach web server"
**Check Transit Gateway:**
```bash
# Get TGW ID
TGW_ID=$(terraform output -raw transit_gateway_id)

# Check TGW attachments
aws ec2 describe-transit-gateway-vpc-attachments \
  --filters "Name=transit-gateway-id,Values=$TGW_ID"

# Check route tables
./verify_architecture.sh
```

### Getting Help

1. **Automated Checks:**
   ```bash
   ./verify_architecture.sh        # Infrastructure
   ./run_application_check.sh      # Application
   ```

2. **Manual Investigation:**
   ```bash
   terraform output -json | jq .   # Get all IPs and IDs
   aws ec2 describe-instances      # Check EC2 status
   terraform show                  # View current state
   ```

3. **Logs:**
   ```bash
   # On any server
   sudo journalctl -u cloud-final -n 100
   sudo journalctl -u nginx -n 50
   sudo journalctl -u hospital_app -n 50
   sudo journalctl -u mysqld -n 50
   ```

---

## 🎓 Advanced Topics

### Custom CIDR Blocks

Edit `variables.tf`:
```terraform
variable "vpc_cidr" {
  default = "10.0.0.0/16"  # Main VPC
}

variable "hospital_campus_cidr" {
  default = "10.201.0.0/16"  # Campus VPC
}

variable "hospital_clinic_cidr" {
  default = "10.202.0.0/16"  # Clinic VPC
}
```

### Adding More Hospital Locations

1. Copy `hospital_vpcs.tf` and modify for new VPC
2. Update Transit Gateway attachments
3. Add routes in main VPC route tables
4. Update security groups with new CIDR

### Enabling Public Web Access (Not Recommended)

To enable public internet access to the web application:

```terraform
# In main.tf, add to aws_security_group.web:
ingress {
  description = "HTTP from Internet"
  from_port   = 80
  to_port     = 80
  protocol    = "tcp"
  cidr_blocks = ["0.0.0.0/0"]
}
```

**Warning:** This is not recommended for production healthcare workloads.

### Cost Optimization

Current resources and approximate costs:
- 6 EC2 instances (t3.micro): ~$0.01/hour each
- 3 NAT Gateways: ~$0.045/hour each + data transfer
- 1 Transit Gateway: ~$0.05/hour + data processing
- 1 Application Load Balancer: ~$0.025/hour

**To reduce costs:**
- Use t3.nano instead of t3.micro
- Reduce NAT Gateways to 1 per VPC
- Stop instances when not in use: `terraform destroy`

### Backup and Disaster Recovery

```bash
# Export Terraform state
terraform state pull > terraform.tfstate.backup

# Backup MySQL database
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$BASTION_IP
ssh db
sudo mysqldump -u hospital_app -p hospital_db > backup.sql

# Create AMI of instances
aws ec2 create-image --instance-id <ID> --name "web-backup-$(date +%Y%m%d)"
```

---

## 📚 Additional Resources

### Documentation Files
- **3TIER_APPLICATION_GUIDE.md** - Application details, endpoints, demo script
- **DATADOG_SYNTHETIC_SUCCESS.md** - Synthetic monitoring deployment, troubleshooting, usage

### Terraform Commands
```bash
# Common operations
terraform init                        # Initialize providers
terraform validate                    # Validate syntax
terraform fmt                         # Format code
terraform plan -refresh=true -out=tfplan  # Preview changes (always refresh)
terraform apply "tfplan"              # Apply changes
terraform destroy                     # Destroy all resources
terraform output                      # View outputs
terraform state list        # List resources
terraform refresh           # Sync state with AWS
```

### AWS CLI Helpers
```bash
# List running instances
aws ec2 describe-instances --filters "Name=instance-state-name,Values=running" --query 'Reservations[*].Instances[*].[Tags[?Key==`Name`].Value|[0],PublicIpAddress,PrivateIpAddress]' --output table

# Check Transit Gateway
aws ec2 describe-transit-gateways

# Check VPCs
aws ec2 describe-vpcs --query 'Vpcs[*].[VpcId,CidrBlock,Tags[?Key==`Name`].Value|[0]]' --output table
```

---

## 🎯 Quick Reference

### Get Current IPs
```bash
terraform output -json | jq .
BASTION_IP=$(terraform output -json | jq -r '.bastion_server.value.public_ip')
CAMPUS_IP=$(terraform output -json | jq -r '.hospital_campus.value.client_public_ip')
CLINIC_IP=$(terraform output -json | jq -r '.hospital_clinic.value.client_public_ip')
```

### SSH Access
```bash
# Bastion
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$BASTION_IP

# From bastion (shortcuts configured)
ssh web
ssh app
ssh db

# Hospital clients
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$CAMPUS_IP
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$CLINIC_IP
```

### Test Application
```bash
# Automated (recommended)
./run_application_check.sh

# Manual from bastion
ssh -i ~/.ssh/my_key_pair.pem ec2-user@$BASTION_IP
curl http://10.0.0.23/api/health
```

---

## 🏥 Hospital Use Case

This demo simulates a real hospital cloud migration where:

1. **Main Hospital IT** runs core applications in Main VPC (AWS)
2. **Campus Location** accesses applications via secure Transit Gateway
3. **Clinic Location** accesses applications via secure Transit Gateway
4. **IT Administrators** manage via bastion host
5. **Applications** remain internal (not exposed to internet)
6. **Monitoring** tracks all systems via Datadog

This architecture demonstrates:
- ✅ Secure multi-location connectivity
- ✅ Zero-trust security model
- ✅ Production-grade infrastructure
- ✅ HIPAA-compliant design
- ✅ Real-world 3-tier application

---

**Last Updated:** October 21, 2025  
**Terraform Version:** >= 1.0  
**AWS Provider:** ~> 5.0  
**Datadog Provider:** ~> 3.0  
**Region:** us-east-1 (configurable)

**Project Status:** ✅ Production-Ready with Synthetic Monitoring  
**Security Level:** Enterprise-Grade (Internal Access Only)  
**Monitoring:** Datadog Infrastructure + Synthetic (Private Locations)
