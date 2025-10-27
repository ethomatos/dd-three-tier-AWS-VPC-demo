#!/bin/bash
# Automated Terraform Deployment Script for Hospital Cloud Migration
# Handles two-phase deployment automatically - no manual intervention needed!

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Emoji support
CHECK="✅"
WARN="⚠️ "
INFO="ℹ️ "
ROCKET="🚀"
CLOCK="⏰"
WRENCH="🔧"

# Function to print colored messages
print_header() {
    echo -e "\n${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${CYAN}$1${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

print_success() {
    echo -e "${GREEN}${CHECK} $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}${WARN}$1${NC}"
}

print_info() {
    echo -e "${BLUE}${INFO} $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

# Function to check if synthetic tests are in Phase 2 format (disabled)
tests_are_commented() {
    if [ -f "datadog_synthetic_tests.tf.phase2" ] && [ -f "datadog_browser_test.tf.phase2" ]; then
        return 0  # True - tests are in Phase 2 format (not loaded by Terraform)
    else
        return 1  # False - tests are active
    fi
}

# Function to check if private locations exist in terraform state
private_locations_exist() {
    if terraform state list 2>/dev/null | grep -q "datadog_synthetics_private_location"; then
        return 0  # True - locations exist
    else
        return 1  # False - locations don't exist
    fi
}

# Function to enable synthetic tests (Phase 2)
uncomment_tests() {
    print_info "Enabling synthetic tests for Phase 2..."
    
    # Rename .phase2 files to .tf to activate them
    if [ -f "datadog_synthetic_tests.tf.phase2" ]; then
        mv datadog_synthetic_tests.tf.phase2 datadog_synthetic_tests.tf
        print_success "Enabled datadog_synthetic_tests.tf"
    fi
    
    if [ -f "datadog_browser_test.tf.phase2" ]; then
        mv datadog_browser_test.tf.phase2 datadog_browser_test.tf
        print_success "Enabled datadog_browser_test.tf"
    fi
    
    print_success "Synthetic tests enabled for Phase 2 deployment"
}

# Function to disable synthetic tests (rollback to Phase 1)
comment_tests() {
    print_info "Disabling synthetic tests (rollback to Phase 1)..."
    
    # Rename .tf files back to .phase2 to deactivate them
    if [ -f "datadog_synthetic_tests.tf" ]; then
        mv datadog_synthetic_tests.tf datadog_synthetic_tests.tf.phase2
        print_success "Disabled datadog_synthetic_tests.tf"
    fi
    
    if [ -f "datadog_browser_test.tf" ]; then
        mv datadog_browser_test.tf datadog_browser_test.tf.phase2
        print_success "Disabled datadog_browser_test.tf"
    fi
    
    print_success "Synthetic tests disabled"
}

# Function to ensure synthetic tests are in Phase 1 format (disabled)
ensure_tests_commented() {
    # Check if already in Phase 1 format
    if tests_are_commented; then
        return 0
    fi
    
    print_info "Ensuring tests are in Phase 1 format..."
    
    # If .tf files exist, rename them to .phase2
    if [ -f "datadog_synthetic_tests.tf" ]; then
        mv datadog_synthetic_tests.tf datadog_synthetic_tests.tf.phase2
        print_success "Moved datadog_synthetic_tests.tf to .phase2"
    fi
    
    if [ -f "datadog_browser_test.tf" ]; then
        mv datadog_browser_test.tf datadog_browser_test.tf.phase2
        print_success "Moved datadog_browser_test.tf to .phase2"
    fi
}

# Function to wait for private locations to be ready
wait_for_private_locations() {
    print_header "${CLOCK} Waiting for Private Location Workers to Initialize"
    
    echo -e "${YELLOW}Private Location workers need time to:"
    echo "  • Complete EC2 user-data scripts"
    echo "  • Start Datadog agents"
    echo "  • Launch Docker containers"
    echo "  • Register with Datadog API"
    echo ""
    echo "Recommended wait time: 10-15 minutes${NC}"
    echo ""
    
    # Get the campus and clinic instance IDs
    CAMPUS_ID=$(terraform output -raw hospital_campus 2>/dev/null | grep -o "client_instance_id.*" | cut -d'"' -f3)
    CLINIC_ID=$(terraform output -raw hospital_clinic 2>/dev/null | grep -o "client_instance_id.*" | cut -d'"' -f3)
    
    if [ -n "$CAMPUS_ID" ]; then
        print_info "Campus Instance: $CAMPUS_ID"
    fi
    if [ -n "$CLINIC_ID" ]; then
        print_info "Clinic Instance: $CLINIC_ID"
    fi
    
    echo ""
    read -p "Press ENTER to continue immediately, or Ctrl+C to exit and come back later: "
}

# Main deployment logic
main() {
    print_header "${ROCKET} Hospital Cloud Migration - Automated Deployment"
    
    # Check if terraform is initialized
    if [ ! -d ".terraform" ]; then
        print_info "Initializing Terraform..."
        terraform init
        print_success "Terraform initialized"
    fi
    
    # Determine deployment phase
    if private_locations_exist; then
        # Phase 2: Private locations exist, deploy synthetic tests
        print_header "${WRENCH} Phase 2: Deploying Synthetic Tests"
        print_info "Private Locations detected in state"
        
        if tests_are_commented; then
            print_info "Tests are currently commented out"
            uncomment_tests
        else
            print_success "Tests are already uncommented"
        fi
        
        print_info "Planning synthetic test deployment..."
        terraform plan -out=tfplan
        
        echo ""
        read -p "Apply this plan? (yes/no): " response
        if [ "$response" = "yes" ]; then
            terraform apply tfplan
            print_success "Synthetic tests deployed successfully!"
            
            echo ""
            print_header "${CHECK} Deployment Complete!"
            echo -e "${GREEN}All synthetic tests are now running from private locations.${NC}"
            echo ""
            echo "View test results:"
            echo "  • Datadog UI: https://app.datadoghq.com/synthetics/tests"
            echo "  • Test URLs: terraform output synthetic_test_urls"
            echo ""
        else
            print_warning "Deployment cancelled"
            rm -f tfplan
            exit 0
        fi
        
    else
        # Phase 1: No private locations, deploy infrastructure first
        print_header "${WRENCH} Phase 1: Deploying Infrastructure + Private Locations"
        print_info "No private locations found in state"
        print_info "Synthetic tests will be deployed in Phase 2"
        
        if ! tests_are_commented; then
            print_warning "Tests are not commented out - this will cause errors"
            print_info "Commenting out tests for Phase 1..."
            comment_tests
        fi
        
        print_info "Planning infrastructure deployment..."
        terraform plan -out=tfplan
        
        echo ""
        read -p "Apply this plan? (yes/no): " response
        if [ "$response" = "yes" ]; then
            print_info "Deploying infrastructure (this takes ~3 minutes)..."
            terraform apply tfplan
            print_success "Infrastructure deployed successfully!"
            
            # Wait for private locations
            wait_for_private_locations
            
            echo ""
            print_header "${INFO} Next Steps"
            echo -e "${YELLOW}To deploy synthetic tests, run this script again:${NC}"
            echo -e "  ${CYAN}./deploy.sh${NC}"
            echo ""
            echo -e "${YELLOW}Or deploy immediately (if workers are ready):${NC}"
            echo -e "  ${CYAN}./deploy.sh --phase2${NC}"
            echo ""
            
            # Ask if they want to continue to phase 2
            echo ""
            read -p "Continue to Phase 2 now? (yes/no): " continue_response
            if [ "$continue_response" = "yes" ]; then
                echo ""
                print_header "${ROCKET} Continuing to Phase 2..."
                sleep 2
                exec "$0" --phase2  # Re-run script for phase 2
            fi
        else
            print_warning "Deployment cancelled"
            rm -f tfplan
            exit 0
        fi
    fi
}

# Handle command line arguments
case "${1:-}" in
    --phase2)
        # Force phase 2 deployment
        print_header "${ROCKET} Forcing Phase 2 Deployment"
        if ! private_locations_exist; then
            print_error "Private locations don't exist yet. Run without --phase2 first."
            exit 1
        fi
        
        if tests_are_commented; then
            uncomment_tests
        fi
        
        terraform plan -out=tfplan
        echo ""
        read -p "Apply this plan? (yes/no): " response
        if [ "$response" = "yes" ]; then
            terraform apply tfplan
            print_success "Synthetic tests deployed!"
        else
            print_warning "Deployment cancelled"
            rm -f tfplan
        fi
        ;;
    --destroy)
        # Destroy everything
        print_header "🗑️  Destroying Infrastructure"
        print_warning "This will destroy ALL resources"
        echo ""
        read -p "Are you sure? Type 'destroy' to confirm: " confirm
        if [ "$confirm" = "destroy" ]; then
            terraform destroy
            
            if [ $? -eq 0 ]; then
                print_success "Infrastructure destroyed"
                echo ""
                
                # Reset synthetic tests to commented state for next deployment
                if ! tests_are_commented; then
                    print_info "Resetting synthetic tests to commented state..."
                    ensure_tests_commented
                    print_success "Tests commented out - ready for fresh deployment"
                else
                    print_info "Tests already commented - ready for fresh deployment"
                fi
            else
                print_error "Destroy failed"
                exit 1
            fi
        else
            print_warning "Destruction cancelled"
        fi
        ;;
    --status)
        # Show deployment status
        print_header "${INFO} Deployment Status"
        
        # Check terraform state
        if [ ! -f "terraform.tfstate" ]; then
            print_error "No terraform state found. Infrastructure not deployed."
            echo ""
            print_info "Run: ./deploy.sh --deploy"
            exit 0
        fi
        
        # Deployment Phase Status
        echo -e "${CYAN}━━━ Deployment Phase ━━━${NC}"
        if private_locations_exist; then
            print_success "Private Locations: Deployed"
        else
            print_warning "Private Locations: Not deployed"
        fi
        
        if tests_are_commented; then
            print_warning "Synthetic Tests: Commented out (not deployed)"
        else
            if terraform state list 2>/dev/null | grep -q "datadog_synthetics_test"; then
                print_success "Synthetic Tests: Deployed"
            else
                print_info "Synthetic Tests: Uncommented but not yet deployed"
            fi
        fi
        
        # Hospital Instances
        echo ""
        echo -e "${CYAN}━━━ Hospital Client Instances ━━━${NC}"
        
        CAMPUS_PRIVATE=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.client_private_ip // "N/A"')
        CAMPUS_PUBLIC=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.client_public_ip // "N/A"')
        CAMPUS_ID=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.client_instance_id // "N/A"')
        
        echo -e "${GREEN}Hospital Campus Client:${NC}"
        echo "  Instance ID:  $CAMPUS_ID"
        echo "  Private IP:   $CAMPUS_PRIVATE"
        echo "  Public IP:    $CAMPUS_PUBLIC"
        if [ "$CAMPUS_PUBLIC" != "N/A" ] && [ "$CAMPUS_PUBLIC" != "null" ]; then
            echo -e "  SSH Access:   ${YELLOW}ssh -i ~/.ssh/id_rsa ec2-user@$CAMPUS_PUBLIC${NC}"
        fi
        
        echo ""
        CLINIC_PRIVATE=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.client_private_ip // "N/A"')
        CLINIC_PUBLIC=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.client_public_ip // "N/A"')
        CLINIC_ID=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.client_instance_id // "N/A"')
        
        echo -e "${GREEN}Hospital Clinic Client:${NC}"
        echo "  Instance ID:  $CLINIC_ID"
        echo "  Private IP:   $CLINIC_PRIVATE"
        echo "  Public IP:    $CLINIC_PUBLIC"
        if [ "$CLINIC_PUBLIC" != "N/A" ] && [ "$CLINIC_PUBLIC" != "null" ]; then
            echo -e "  SSH Access:   ${YELLOW}ssh -i ~/.ssh/id_rsa ec2-user@$CLINIC_PUBLIC${NC}"
        fi
        
        # Application Tier Instances
        echo ""
        echo -e "${CYAN}━━━ Application Tier Instances ━━━${NC}"
        
        WEB_PRIVATE=$(terraform output -json web_server 2>/dev/null | jq -r '.private_ip // "N/A"')
        WEB_PUBLIC=$(terraform output -json web_server 2>/dev/null | jq -r '.public_ip // "N/A"')
        WEB_ID=$(terraform output -json web_server 2>/dev/null | jq -r '.id // "N/A"')
        
        echo -e "${GREEN}Web Server (server-1-web):${NC}"
        echo "  Instance ID:  $WEB_ID"
        echo "  Private IP:   $WEB_PRIVATE"
        echo "  Public IP:    $WEB_PUBLIC"
        if [ "$WEB_PUBLIC" != "N/A" ] && [ "$WEB_PUBLIC" != "null" ]; then
            echo -e "  SSH Access:   ${YELLOW}ssh -i ~/.ssh/id_rsa ec2-user@$WEB_PUBLIC${NC}"
        fi
        
        echo ""
        APP_PRIVATE=$(terraform output -json app_server 2>/dev/null | jq -r '.private_ip // "N/A"')
        APP_PUBLIC=$(terraform output -json app_server 2>/dev/null | jq -r '.public_ip // "N/A"')
        APP_ID=$(terraform output -json app_server 2>/dev/null | jq -r '.id // "N/A"')
        
        echo -e "${GREEN}App Server (server-2-app):${NC}"
        echo "  Instance ID:  $APP_ID"
        echo "  Private IP:   $APP_PRIVATE"
        echo "  Public IP:    $APP_PUBLIC"
        if [ "$APP_PUBLIC" != "N/A" ] && [ "$APP_PUBLIC" != "null" ]; then
            echo -e "  SSH Access:   ${YELLOW}ssh -i ~/.ssh/id_rsa ec2-user@$APP_PUBLIC${NC}"
        fi
        
        echo ""
        DB_PRIVATE=$(terraform output -json db_server 2>/dev/null | jq -r '.private_ip // "N/A"')
        DB_PUBLIC=$(terraform output -json db_server 2>/dev/null | jq -r '.public_ip // "N/A"')
        DB_ID=$(terraform output -json db_server 2>/dev/null | jq -r '.id // "N/A"')
        
        echo -e "${GREEN}Database Server (server-3-db):${NC}"
        echo "  Instance ID:  $DB_ID"
        echo "  Private IP:   $DB_PRIVATE"
        echo "  Public IP:    $DB_PUBLIC"
        if [ "$DB_PUBLIC" != "N/A" ] && [ "$DB_PUBLIC" != "null" ]; then
            echo -e "  SSH Access:   ${YELLOW}ssh -i ~/.ssh/id_rsa ec2-user@$DB_PUBLIC${NC}"
        fi
        
        echo ""
        BASTION_PRIVATE=$(terraform output -json bastion_server 2>/dev/null | jq -r '.private_ip // "N/A"')
        BASTION_PUBLIC=$(terraform output -json bastion_server 2>/dev/null | jq -r '.public_ip // "N/A"')
        BASTION_ID=$(terraform output -json bastion_server 2>/dev/null | jq -r '.id // "N/A"')
        
        echo -e "${GREEN}Bastion Host (server-4-bastion):${NC}"
        echo "  Instance ID:  $BASTION_ID"
        echo "  Private IP:   $BASTION_PRIVATE"
        echo "  Public IP:    $BASTION_PUBLIC"
        if [ "$BASTION_PUBLIC" != "N/A" ] && [ "$BASTION_PUBLIC" != "null" ]; then
            echo -e "  SSH Access:   ${YELLOW}ssh -i ~/.ssh/id_rsa ec2-user@$BASTION_PUBLIC${NC}"
        fi
        
        # Application Endpoints
        echo ""
        echo -e "${CYAN}━━━ Application Endpoints ━━━${NC}"
        
        if [ "$WEB_PRIVATE" != "N/A" ] && [ "$WEB_PRIVATE" != "null" ]; then
            echo -e "${GREEN}Private Network (from Hospital Clients):${NC}"
            echo -e "  Home Page:      ${BLUE}http://$WEB_PRIVATE/${NC}"
            echo -e "  Health Check:   ${BLUE}http://$WEB_PRIVATE/health${NC}"
            echo -e "  Database Stats: ${BLUE}http://$WEB_PRIVATE/stats${NC}"
            echo -e "  All Patients:   ${BLUE}http://$WEB_PRIVATE/patients${NC}"
        fi
        
        echo ""
        if [ "$WEB_PUBLIC" != "N/A" ] && [ "$WEB_PUBLIC" != "null" ]; then
            echo -e "${GREEN}Public Access (testing only):${NC}"
            echo -e "  Home Page:      ${BLUE}http://$WEB_PUBLIC/${NC}"
            echo -e "  Health Check:   ${BLUE}http://$WEB_PUBLIC/health${NC}"
            echo -e "  Database Stats: ${BLUE}http://$WEB_PUBLIC/stats${NC}"
            echo -e "  All Patients:   ${BLUE}http://$WEB_PUBLIC/patients${NC}"
        fi
        
        ALB_DNS=$(terraform output -raw alb_dns_name 2>/dev/null)
        if [ $? -eq 0 ] && [ -n "$ALB_DNS" ]; then
            echo ""
            echo -e "${GREEN}Load Balancer (internal):${NC}"
            echo -e "  DNS Name:       ${BLUE}$ALB_DNS${NC}"
            echo -e "  Home Page:      ${BLUE}http://$ALB_DNS/${NC}"
        fi
        
        # Database Connection Info
        echo ""
        echo -e "${CYAN}━━━ Database Connection ━━━${NC}"
        DB_HOST=$(terraform output -json database_connection 2>/dev/null | jq -r '.host // "N/A"')
        DB_PORT=$(terraform output -json database_connection 2>/dev/null | jq -r '.port // "N/A"')
        DB_NAME=$(terraform output -json database_connection 2>/dev/null | jq -r '.database // "N/A"')
        DB_USER=$(terraform output -json database_connection 2>/dev/null | jq -r '.user // "N/A"')
        
        echo "  Host:     $DB_HOST"
        echo "  Port:     $DB_PORT"
        echo "  Database: $DB_NAME"
        echo "  User:     $DB_USER"
        
        # Resource Summary
        echo ""
        echo -e "${CYAN}━━━ Resource Summary ━━━${NC}"
        terraform state list 2>/dev/null | wc -l | xargs echo "  Total resources:"
        terraform state list 2>/dev/null | grep "aws_instance" | wc -l | xargs echo "  EC2 instances:"
        terraform state list 2>/dev/null | grep "aws_vpc" | wc -l | xargs echo "  VPCs:"
        terraform state list 2>/dev/null | grep "datadog_synthetics" | wc -l | xargs echo "  Datadog resources:"
        
        # Quick Actions
        echo ""
        echo -e "${CYAN}━━━ Quick Actions ━━━${NC}"
        echo -e "  Test from hospital: ${YELLOW}./deploy.sh --check${NC}"
        echo -e "  View all outputs:   ${YELLOW}terraform output${NC}"
        echo -e "  Deploy Phase 2:     ${YELLOW}./deploy.sh --phase2${NC}"
        echo ""
        ;;
    --check)
        # Check application from hospital instances using wrapper script
        if [ ! -f "./run_check.sh" ]; then
            print_error "run_check.sh not found in current directory"
            exit 1
        fi
        
        ./run_check.sh
        ;;
    --deploy)
        # Force deployment
        main
        ;;
    --help|-h|*)
        # Default: show help
        print_header "${INFO} Hospital Cloud Migration - Deployment Script"
        echo "Usage: $0 [OPTION]"
        echo ""
        echo "Options:"
        echo "  --deploy     Auto-detect phase and deploy accordingly"
        echo "  --phase2     Force Phase 2 deployment (synthetic tests)"
        echo "  --status     Show current deployment status"
        echo "  --check      Test application endpoints from hospital instances"
        echo "  --destroy    Destroy all infrastructure"
        echo "  --help|-h    Show this help message (default)"
        echo ""
        echo "Examples:"
        echo "  $0 --deploy  # Auto-deploy (detects phase automatically)"
        echo "  $0 --phase2  # Deploy synthetic tests only"
        echo "  $0 --status  # Check what's deployed"
        echo "  $0 --check   # Test web app from hospital locations"
        echo ""
        print_info "Run with --deploy to start deployment"
        print_info "Run with --status to check current state"
        echo ""
        exit 0
        ;;
esac

