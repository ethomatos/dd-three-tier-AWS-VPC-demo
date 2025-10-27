#!/bin/bash
# Wrapper script to test application from all hospital client instances
# This script calls check_application.sh for each hospital location

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

print_header() {
    echo -e "\n${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${CYAN}$1${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

# Check if check_application.sh exists
if [ ! -f "./check_application.sh" ]; then
    print_error "check_application.sh not found in current directory"
    exit 1
fi

# Make sure it's executable
chmod +x ./check_application.sh

print_header "🏥 Hospital Application Connectivity Test"

# Get hospital instance IPs from terraform output
CAMPUS_IP=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.client_public_ip')
CLINIC_IP=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.client_public_ip')

if [ -z "$CAMPUS_IP" ] || [ "$CAMPUS_IP" = "null" ]; then
    print_error "Could not retrieve Campus hospital IP from terraform output"
    exit 1
fi

if [ -z "$CLINIC_IP" ] || [ "$CLINIC_IP" = "null" ]; then
    print_error "Could not retrieve Clinic hospital IP from terraform output"
    exit 1
fi

print_info "Testing application access from both hospital locations"
echo ""

# Test from Campus hospital
./check_application.sh "Hospital Campus" "$CAMPUS_IP"

# Test from Clinic hospital
./check_application.sh "Hospital Clinic" "$CLINIC_IP"

print_header "✅ All Hospital Tests Complete"

print_info "Application is accessible from both hospital locations"
echo -e "${BLUE}Next steps:${NC}"
echo "  • Check Datadog dashboards for metrics"
echo "  • View synthetic test results: ./deploy.sh --status"
echo "  • Simulate TGW outage: ./simulate_tgw_outage.sh --menu"
echo ""
