# GitHub Repository Security Configuration

This document summarizes the security measures implemented to protect sensitive credentials and data in this repository.

---

## 🔐 Protected Sensitive Data

The following sensitive information is **excluded from version control** via `.gitignore`:

### 1. **API Keys and Credentials**
- ✅ **Datadog API Key** - Removed from `variables.tf`, must be provided in `terraform.tfvars`
- ✅ **Datadog Application Key** - Must be provided in `terraform.tfvars`
- ✅ **AWS Credentials** - Should be configured via AWS CLI or environment variables
- ✅ **terraform.tfvars** - Contains all user-specific credentials (ignored by git)

### 2. **Terraform State Files**
- ✅ `*.tfstate` - Contains sensitive resource details and outputs
- ✅ `*.tfstate.*` - Backup state files
- ✅ `.terraform/` - Provider plugins and cached data
- ✅ `.terraform.lock.hcl` - Lock file for provider versions

### 3. **SSH Keys and Certificates**
- ✅ `*.pem` - EC2 private keys
- ✅ `*.key` - Any private key files
- ✅ `*.pub` - Public key files (optional to ignore)
- ✅ `id_rsa*` - SSH identity files
- ✅ `id_ed25519*` - Modern SSH identity files

### 4. **Logs and Temporary Files**
- ✅ `*.log` - Deployment logs that may contain sensitive output
- ✅ `deploy.log` - Specific deployment log
- ✅ `*.tfplan` - Terraform plan files (may contain sensitive data)
- ✅ `*.bak` - Backup files
- ✅ `tmp_*.sh` - Temporary scripts
- ✅ `test_*.sh` - Test scripts

### 5. **Datadog Private Location Configs**
- ✅ `datadog_pl_worker*.yaml` - Contains authentication tokens for Datadog synthetic monitoring private locations

### 6. **Environment Files**
- ✅ `.env` - Environment variable files
- ✅ `.env.*` - Environment-specific files
- ✅ `.aws/` - Local AWS configuration directory

### 7. **IDE and OS Files**
- ✅ `.vscode/` - VSCode settings
- ✅ `.idea/` - IntelliJ/PyCharm settings
- ✅ `.DS_Store` - macOS metadata
- ✅ `Thumbs.db` - Windows metadata

---

## 📄 Files Safe to Commit

The following files are **safe to commit** and are included in the repository:

### Configuration Files
- ✅ `variables.tf` - Variable definitions (no hardcoded values)
- ✅ `terraform.tfvars.example` - Template with placeholder values
- ✅ `main.tf` - Infrastructure definitions (no secrets)
- ✅ `outputs.tf` - Output definitions
- ✅ `hospital_vpcs.tf` - Hospital VPC configurations
- ✅ `datadog_*.tf` - Datadog resource definitions

### Scripts
- ✅ `deploy.sh` - Deployment automation script
- ✅ `simulate_tgw_outage.sh` - TGW outage simulation
- ✅ `check_application.sh` - Application health checks
- ✅ `run_check.sh` - Check orchestration

### Documentation
- ✅ `README.md` - Project overview
- ✅ `SETUP.md` - Setup instructions
- ✅ All other `.md` files - Documentation

---

## 🛡️ Security Best Practices Implemented

### 1. **Credential Separation**
- Hardcoded credentials **removed** from all `.tf` files
- Credentials only in `terraform.tfvars` (which is git-ignored)
- Template file (`terraform.tfvars.example`) provided for users

### 2. **Sensitive Variable Marking**
Variables containing secrets are marked as sensitive in `variables.tf`:
```hcl
variable "datadog_api_key" {
  description = "Datadog API key for agent installation"
  type        = string
  sensitive   = true  # Prevents exposure in logs
  # No default value - must be provided
}
```

### 3. **Comprehensive .gitignore**
- Follows [Terraform .gitignore best practices](https://github.com/github/gitignore/blob/main/Terraform.gitignore)
- Extended with additional patterns for:
  - SSH keys
  - Logs
  - Environment files
  - Datadog configs
  - IDE files

### 4. **Documentation for Users**
- `SETUP.md` provides clear instructions for obtaining credentials
- `terraform.tfvars.example` shows exact format needed
- README warns against committing sensitive files

---

## 🔍 Pre-Commit Checklist

Before committing, verify:

```bash
# 1. Check git status - ensure no sensitive files are staged
git status

# 2. Verify terraform.tfvars is ignored
git check-ignore terraform.tfvars  # Should output: terraform.tfvars

# 3. Check for accidentally staged secrets
git diff --staged | grep -i -E "(api_key|secret|password|credential)"

# 4. Verify no .pem or .key files are staged
git ls-files | grep -E "\.(pem|key)$"  # Should be empty
```

---

## 🚨 What to Do If Credentials Are Exposed

If you accidentally commit credentials to GitHub:

### 1. **Immediately Revoke Compromised Credentials**
- **Datadog API Key**: Revoke at [Datadog API Keys](https://app.datadoghq.com/organization-settings/api-keys)
- **Datadog App Key**: Revoke at [Datadog Application Keys](https://app.datadoghq.com/organization-settings/application-keys)
- **AWS Access Keys**: Deactivate at [AWS IAM Console](https://console.aws.amazon.com/iam/home#/security_credentials)

### 2. **Generate New Credentials**
- Create new API keys with same permissions
- Update `terraform.tfvars` with new keys

### 3. **Remove from Git History**
If pushed to GitHub, credentials remain in git history even after deletion. Options:

**Option A: BFG Repo-Cleaner (Recommended)**
```bash
# Install BFG
brew install bfg  # macOS
# or download from https://rtyley.github.io/bfg-repo-cleaner/

# Remove file from history
bfg --delete-files terraform.tfvars

# Clean up and force push
git reflog expire --expire=now --all && git gc --prune=now --aggressive
git push --force
```

**Option B: git-filter-repo**
```bash
# Install git-filter-repo
pip install git-filter-repo

# Remove file from history
git filter-repo --path terraform.tfvars --invert-paths

# Force push
git push --force
```

**Option C: Contact GitHub Support**
For private repositories, you can also [request GitHub to purge cached views](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository).

### 4. **Notify Your Team**
If this is a team repository, inform all members about the exposure and credential rotation.

---

## 📚 Additional Resources

- [Terraform Security Best Practices](https://www.terraform.io/docs/cloud/guides/recommended-practices/index.html)
- [GitHub: Removing Sensitive Data](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository)
- [AWS Security Best Practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)
- [Datadog API Key Security](https://docs.datadoghq.com/account_management/api-app-keys/)

---

## ✅ Repository Status

- ✅ All hardcoded secrets removed
- ✅ Comprehensive `.gitignore` in place
- ✅ Template file (`terraform.tfvars.example`) provided
- ✅ Sensitive variables marked in Terraform
- ✅ Documentation updated with security warnings
- ✅ Ready for GitHub push

**Last Updated:** $(date)

