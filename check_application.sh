#!/bin/bash
# Script to check application endpoints from hospital client instances
# This simulates real user access from hospital locations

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

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

# Get hospital instance to test from
HOSPITAL_NAME=$1
HOSPITAL_IP=$2

if [ -z "$HOSPITAL_NAME" ] || [ -z "$HOSPITAL_IP" ]; then
    print_error "Usage: $0 <hospital_name> <hospital_ip>"
    exit 1
fi

# Get web server private IP
WEB_SERVER_IP=$(terraform output -json web_server 2>/dev/null | jq -r '.private_ip')

if [ -z "$WEB_SERVER_IP" ] || [ "$WEB_SERVER_IP" = "null" ]; then
    print_error "Could not retrieve web server IP from terraform output"
    exit 1
fi

print_header "Testing from ${HOSPITAL_NAME}"
echo -e "${BLUE}Hospital IP:${NC} ${HOSPITAL_IP}"
echo -e "${BLUE}Web Server:${NC}  ${WEB_SERVER_IP}"
echo ""

# Test 1: ICMP connectivity
print_info "Test 1: ICMP Ping"
if ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 ec2-user@${HOSPITAL_IP} \
    "ping -c 3 -W 2 ${WEB_SERVER_IP} > /dev/null 2>&1"; then
    print_success "Ping successful"
else
    print_error "Ping failed"
fi

# Test 2: HTTP /health endpoint
print_info "Test 2: Health Endpoint"
HEALTH_RESPONSE=$(ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 ec2-user@${HOSPITAL_IP} \
    "curl -s -m 5 http://${WEB_SERVER_IP}/health" 2>/dev/null)

if echo "$HEALTH_RESPONSE" | grep -q "healthy"; then
    print_success "Health endpoint: ${HEALTH_RESPONSE}"
else
    print_error "Health endpoint failed or returned unexpected response"
fi

# Test 3: HTTP /stats endpoint
print_info "Test 3: Stats Endpoint"
STATS_RESPONSE=$(ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 ec2-user@${HOSPITAL_IP} \
    "curl -s -m 5 http://${WEB_SERVER_IP}/stats" 2>/dev/null)

if echo "$STATS_RESPONSE" | grep -q "Database statistics"; then
    print_success "Stats endpoint responding"
else
    print_error "Stats endpoint failed"
fi

# Test 4: HTTP /patients endpoint
print_info "Test 4: Patients Endpoint"
PATIENTS_RESPONSE=$(ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 ec2-user@${HOSPITAL_IP} \
    "curl -s -m 5 http://${WEB_SERVER_IP}/patients" 2>/dev/null)

if echo "$PATIENTS_RESPONSE" | grep -q "database_contacted"; then
    print_success "Patients endpoint responding"
else
    print_error "Patients endpoint failed"
fi

# Test 5: Homepage
print_info "Test 5: Homepage"
HOMEPAGE_RESPONSE=$(ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 ec2-user@${HOSPITAL_IP} \
    "curl -s -m 5 http://${WEB_SERVER_IP}/" 2>/dev/null)

if echo "$HOMEPAGE_RESPONSE" | grep -q "Hospital Patient Portal"; then
    print_success "Homepage loaded successfully"
else
    print_error "Homepage failed to load"
fi

echo ""
print_success "Testing from ${HOSPITAL_NAME} complete!"
echo ""
