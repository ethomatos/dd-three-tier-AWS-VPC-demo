# Setup Guide

This guide will help you set up and deploy the Hospital Server Monitoring infrastructure.

## Prerequisites

Before you begin, ensure you have the following:

### Required Tools
- [Terraform](https://www.terraform.io/downloads.html) (v1.0+)
- [AWS CLI](https://aws.amazon.com/cli/) (configured with credentials)
- [jq](https://stedolan.github.io/jq/) (for JSON parsing in scripts)
- SSH client (for server access)

### Required Accounts
1. **AWS Account** with appropriate permissions to create:
   - VPCs, Subnets, Route Tables
   - EC2 Instances
   - Transit Gateway
   - NAT Gateways
   - Application Load Balancers
   - Security Groups

2. **Datadog Account** (free trial or paid)
   - Sign up at [https://www.datadoghq.com/](https://www.datadoghq.com/)

---

## Step 1: Clone the Repository

```bash
git clone <your-repo-url>
cd server_monitoring
```

---

## Step 2: Configure AWS Credentials

Configure your AWS credentials using one of these methods:

### Option A: AWS CLI Configuration (Recommended)
```bash
aws configure
```
Enter your:
- AWS Access Key ID
- AWS Secret Access Key
- Default region (e.g., `us-east-1`)
- Default output format (e.g., `json`)

### Option B: Environment Variables
```bash
export AWS_ACCESS_KEY_ID="your_access_key"
export AWS_SECRET_ACCESS_KEY="your_secret_key"
export AWS_DEFAULT_REGION="us-east-1"
```

### Option C: AWS Credentials File
Create `~/.aws/credentials`:
```ini
[default]
aws_access_key_id = your_access_key
aws_secret_access_key = your_secret_key
```

---

## Step 3: Create AWS EC2 Key Pair

Create an EC2 key pair for SSH access to the bastion host:

1. Go to [AWS EC2 Console → Key Pairs](https://console.aws.amazon.com/ec2/home#KeyPairs)
2. Click **"Create key pair"**
3. Name: `hospital-bastion` (or your preferred name)
4. Key type: **RSA**
5. Format: **`.pem`** (for macOS/Linux) or **`.ppk`** (for Windows/PuTTY)
6. Click **"Create key pair"** and save the file securely
7. Set proper permissions (macOS/Linux only):
   ```bash
   chmod 400 ~/Downloads/hospital-bastion.pem
   ```

---

## Step 4: Get Datadog API Keys

### Get Datadog API Key
1. Log into [Datadog](https://app.datadoghq.com/)
2. Go to **Organization Settings** → **[API Keys](https://app.datadoghq.com/organization-settings/api-keys)**
3. Click **"New Key"** or copy an existing key
4. Save this key securely

### Get Datadog Application Key
1. In Datadog, go to **Organization Settings** → **[Application Keys](https://app.datadoghq.com/organization-settings/application-keys)**
2. Click **"New Key"**
3. Name: `Terraform Hospital Monitoring`
4. Click **"Create Key"** and copy it
5. Save this key securely

### Identify Your Datadog Site
Your Datadog site URL tells you which site to use:
- `app.datadoghq.com` → `datadoghq.com` (US1)
- `app.datadoghq.eu` → `datadoghq.eu` (EU1)
- `us3.datadoghq.com` → `us3.datadoghq.com` (US3)
- `us5.datadoghq.com` → `us5.datadoghq.com` (US5)

---

## Step 5: Configure Terraform Variables

1. **Copy the example file:**
   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```

2. **Edit `terraform.tfvars`** with your actual values:
   ```bash
   nano terraform.tfvars
   # or use your preferred editor
   ```

3. **Fill in the required values:**
   ```hcl
   aws_region      = "us-east-1"          # Your AWS region
   key_name        = "hospital-bastion"    # Your EC2 key pair name
   datadog_api_key = "abc123..."           # Your Datadog API key
   datadog_app_key = "xyz789..."           # Your Datadog App key
   datadog_site    = "datadoghq.com"      # Your Datadog site
   ```

4. **Verify your configuration:**
   ```bash
   # Check that terraform.tfvars exists and is ignored by git
   ls -la terraform.tfvars
   git status  # Should NOT show terraform.tfvars
   ```

---

## Step 6: Initialize Terraform

```bash
terraform init
```

This will:
- Download required provider plugins (AWS, Datadog, TLS)
- Initialize the backend
- Prepare the working directory

---

## Step 7: Deploy Infrastructure

### Option A: Automated Deployment (Recommended)

Use the deployment script for a guided, phased deployment:

```bash
./deploy.sh --deploy
```

This script will:
1. **Phase 1:** Deploy VPCs, EC2 instances, Transit Gateway (~3 minutes)
2. **Wait:** Allow Datadog agents to initialize (~2 minutes)
3. **Phase 2:** Deploy synthetic monitoring tests (~1 minute)

### Option B: Manual Deployment

If you prefer manual control:

```bash
# Phase 1: Deploy infrastructure
terraform apply

# Wait 2-3 minutes for instances to initialize

# Phase 2: Enable synthetic tests
mv datadog_browser_test.tf.phase2 datadog_browser_test.tf
mv datadog_synthetic_tests.tf.phase2 datadog_synthetic_tests.tf
terraform apply
```

---

## Step 8: Verify Deployment

### Check Deployment Status
```bash
./deploy.sh --status
```

This shows:
- All EC2 instance details (IPs, status)
- Application endpoints
- Database connection info
- VPC and Transit Gateway configuration

### Test Application Endpoints
```bash
./deploy.sh --check
```

This tests connectivity from both hospital locations to:
- Homepage
- Health endpoint
- Stats endpoint
- Patients endpoint

### Access the Application

Get the web server URL:
```bash
terraform output application_urls
```

Or directly:
```bash
WEB_IP=$(terraform output -json web_server | jq -r '.public_ip')
echo "http://$WEB_IP"
```

---

## Step 9: Explore Datadog Monitoring

1. **Log into Datadog**: [https://app.datadoghq.com/](https://app.datadoghq.com/)

2. **Infrastructure Monitoring**:
   - Go to **Infrastructure** → **Host Map**
   - You should see 6 hosts:
     - Web Server
     - App Server
     - Database Server
     - Bastion Host
     - Hospital Campus Client
     - Hospital Clinic Client

3. **Synthetic Monitoring**:
   - Go to **Synthetic Monitoring** → **Tests**
   - You should see 6 tests:
     - Browser Test (Hospital Portal)
     - ICMP Ping Test
     - HTTP Health Check
     - HTTP Stats Check
     - HTTP Patients Check
     - HTTP Homepage Check

4. **APM (Application Performance Monitoring)**:
   - Go to **APM** → **Services**
   - Look for `hospital-app` service

5. **Database Monitoring**:
   - Go to **Database Monitoring**
   - Look for the MySQL instance

---

## Step 10: Simulate TGW Outages (Optional)

Test your monitoring by simulating Transit Gateway outages:

```bash
./simulate_tgw_outage.sh
```

Available scenarios:
1. **Remove TGW Routes** - Complete outage
2. **Isolate Main VPC** - Bi-directional failure
3. **Disable TGW Attachments** - Clean shutdown simulation
4. **Route Poisoning** - Partial/asymmetric outage
5. **Bandwidth Overload** - Performance degradation

See [TGW_OUTAGE_SCENARIOS.md](TGW_OUTAGE_SCENARIOS.md) for details.

---

## Troubleshooting

### Terraform Errors

**Error: No valid credential sources found**
- Solution: Configure AWS credentials (see Step 2)

**Error: Missing required variable**
- Solution: Ensure `terraform.tfvars` exists with all required values

**Error: EC2 key pair not found**
- Solution: Create the key pair in AWS console (see Step 3)

### Deployment Issues

**Instances fail to start**
- Check AWS quotas: [AWS Service Quotas Console](https://console.aws.amazon.com/servicequotas/)
- Verify you have sufficient EC2 instance limits

**Datadog agents not reporting**
- Verify API key is correct in `terraform.tfvars`
- Check Datadog site matches your account
- Wait 2-3 minutes after deployment for agents to initialize

**SSH connection refused**
- Ensure your IP is detected correctly (check `./deploy.sh --status`)
- Verify security groups allow SSH from your IP
- Confirm key pair file has correct permissions (`chmod 400`)

### Application Issues

**Cannot access web server**
- Get current public IP: `curl https://api.ipify.org`
- Update security group if IP changed
- Check EC2 instance status in AWS console

**Database connection errors**
- Verify DB instance is running: `./deploy.sh --status`
- Check security group rules allow traffic between app and DB

---

## Cost Estimation

This infrastructure runs the following resources:

**EC2 Instances:**
- 6x t3.micro instances (~$0.01/hour each = $0.06/hour)
- Monthly: ~$43.80 (720 hours × $0.06)

**Networking:**
- 3x NAT Gateways (~$0.045/hour each = $0.135/hour)
- Monthly: ~$97.20
- Data transfer: Variable based on usage

**Transit Gateway:**
- TGW itself: ~$0.05/hour
- Monthly: ~$36.00
- TGW attachments: ~$0.05/hour each × 3 = $0.15/hour
- Monthly: ~$108.00

**Total Estimated Monthly Cost: ~$285**

> **💡 Cost-Saving Tips:**
> - Destroy infrastructure when not in use: `./deploy.sh --destroy`
> - Use smaller instance types for testing
> - Deploy only during business hours
> - Remove NAT Gateways if egress not needed

---

## Cleanup

### Destroy All Infrastructure

```bash
./deploy.sh --destroy
```

Or manually:
```bash
# Disable synthetic tests first
mv datadog_browser_test.tf datadog_browser_test.tf.phase2
mv datadog_synthetic_tests.tf datadog_synthetic_tests.tf.phase2

# Destroy everything
terraform destroy
```

**⚠️ Warning:** This will permanently delete all resources. Data cannot be recovered.

---

## Security Best Practices

### Protect Sensitive Files

Never commit these files to version control:
- ✅ `terraform.tfvars` (ignored by .gitignore)
- ✅ `terraform.tfstate*` (ignored by .gitignore)
- ✅ `*.pem` SSH keys (ignored by .gitignore)
- ✅ `.terraform/` directory (ignored by .gitignore)

### Rotate Credentials Regularly

- Rotate AWS access keys every 90 days
- Rotate Datadog API keys annually
- Update EC2 key pairs periodically

### Use IAM Best Practices

- Use IAM roles with least privilege
- Enable MFA on AWS root account
- Create separate IAM users for team members
- Use AWS Organizations for multi-account setup

---

## Additional Resources

- **Architecture Documentation**: See [README.md](README.md)
- **TGW Outage Simulations**: See [TGW_OUTAGE_SCENARIOS.md](TGW_OUTAGE_SCENARIOS.md)
- **Deployment Guide**: See [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md)
- **Database Monitoring**: See [DATADOG_DATABASE_MONITORING.md](DATADOG_DATABASE_MONITORING.md)
- **APM Setup**: See [APM_DBM_CORRELATION.md](APM_DBM_CORRELATION.md)

---

## Support

For issues or questions:
1. Check the [Troubleshooting](#troubleshooting) section above
2. Review Terraform documentation: [https://www.terraform.io/docs](https://www.terraform.io/docs)
3. Check Datadog documentation: [https://docs.datadoghq.com/](https://docs.datadoghq.com/)
4. Open an issue in the repository

---

## License

This project is provided as-is for educational and demonstration purposes.

