# 🚀 Quick Start Guide
## Deploy in 60 Seconds

---

## ⚡ Super Simple Deployment

No need to remember phases, uncomment code, or manage dependencies. The automated script handles everything!

### 1️⃣ First Time Setup (One Time Only)

```bash
# Make sure AWS credentials are configured
aws configure

# Set your Datadog keys in terraform.tfvars
cat > terraform.tfvars << EOF
datadog_api_key = "your-datadog-api-key-here"
datadog_app_key = "your-datadog-app-key-here"
datadog_env = "hss"
EOF
```

### 2️⃣ Deploy Everything (Automated)

```bash
# View help and options:
./deploy.sh

# Deploy everything:
./deploy.sh --deploy
```

**That's it!** 🎉

The script will:
- ✅ Auto-detect what phase you're on
- ✅ Deploy infrastructure first (Phase 1)
- ✅ Wait for private locations to initialize
- ✅ Automatically uncomment synthetic tests
- ✅ Deploy synthetic tests (Phase 2)
- ✅ Show you the results

---

## 📊 Check Status & Test Application

```bash
# Check deployment status
./deploy.sh --status

# Test application from hospital instances
./deploy.sh --check
```

**Status** shows:
- What's deployed
- What's pending
- Resource counts

**Check** tests:
- Health endpoint
- Stats endpoint
- Patients endpoint
- Web UI
- From both hospital locations (Campus & Clinic)

**Check Features:**
- ✅ Supports encrypted SSH keys with passphrase prompts
- ✅ Auto-detects common SSH key files (~/.ssh/id_rsa, ~/.ssh/id_ed25519)
- ✅ Shows which EC2 key pair is required
- ✅ Validates public IPs before connecting
- ✅ Provides manual test commands for troubleshooting

---

## 🔄 Manual Phase Control (Optional)

If you want to manually control the phases:

```bash
# Phase 1 only (infrastructure)
./deploy.sh --deploy
# Wait 10-15 minutes...

# Phase 2 only (synthetic tests)
./deploy.sh --phase2
```

---

## 🗑️ Clean Up

```bash
# Destroy everything
./deploy.sh --destroy
```

---

## 🎯 What Gets Deployed

### Phase 1 (Auto)
- 3 VPCs with Transit Gateway
- 6 EC2 instances (Web, App, DB, Bastion, 2 Hospital Clients)
- Load Balancer, NAT Gateways, Security Groups
- 2 Datadog Private Locations
- **Time:** ~3 minutes + 10-15 min initialization

### Phase 2 (Auto)
- 4 API Synthetic Tests (ICMP, HTTP endpoints)
- 1 Browser Synthetic Test (User journey)
- **Time:** ~30 seconds

---

## 📈 After Deployment

### View Your Infrastructure

```bash
# Get all outputs
terraform output

# Get specific info
terraform output application_urls
terraform output datadog_private_location_campus
```

### Access Your Application

```bash
# SSH to bastion (from outputs)
ssh -i bastion_key.pem ec2-user@<bastion-ip>

# From bastion, access web server
curl http://10.0.0.x/
curl http://10.0.0.x/health
curl http://10.0.0.x/patients
```

### Check Datadog

- **Synthetic Tests:** https://app.datadoghq.com/synthetics/tests
- **Private Locations:** https://app.datadoghq.com/synthetics/settings/private-locations
- **Infrastructure:** https://app.datadoghq.com/infrastructure

---

## 🐛 Something Wrong?

### Check Status
```bash
./deploy.sh --status
```

### View Logs
```bash
# Terraform state
terraform state list

# Recent outputs
terraform output
```

### Start Over
```bash
# Destroy everything
./deploy.sh --destroy

# Deploy again
./deploy.sh --deploy
```

---

## 💡 Pro Tips

1. **First deployment?** Run `./deploy.sh --deploy` and let it handle everything
2. **Updating code?** Run `./deploy.sh --deploy` - it detects changes automatically
3. **Want to see the plan first?** Run `terraform plan` manually
4. **Need help?** Just run `./deploy.sh` (shows help by default)

---

## 🎉 Success!

Once deployed, you'll have:
- ✅ Full 3-tier application running
- ✅ Multi-VPC architecture with Transit Gateway
- ✅ 5 synthetic tests monitoring from 2 locations
- ✅ Network path monitoring
- ✅ Complete observability in Datadog

**Estimated Total Time:** 15-20 minutes (mostly waiting for AWS resources)

**Estimated Cost:** ~$400-500/month (AWS infrastructure)

---

## 📚 More Details?

- **Full Guide:** See `DEPLOYMENT_GUIDE.md`
- **Architecture:** See `README.md`
- **Terraform Details:** See `TERRAFORM_DEPLOYMENT_SEQUENCE.md`
- **Troubleshooting:** See `DEPLOYMENT_GUIDE.md`

