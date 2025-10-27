#!/bin/bash
# Transit Gateway Outage Simulation Script
# This script provides various methods to simulate TGW failures for testing monitoring/alerting

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

CHECK="✅"
WARN="⚠️ "
ERROR="❌"

print_header() {
    echo -e "\n${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${CYAN}$1${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

print_success() { echo -e "${GREEN}${CHECK} $1${NC}"; }
print_warning() { echo -e "${YELLOW}${WARN}$1${NC}"; }
print_error() { echo -e "${RED}${ERROR} $1${NC}"; }
print_info() { echo -e "${BLUE}ℹ️  $1${NC}"; }

# Get resource IDs from Terraform
get_resource_ids() {
    echo "Fetching resource IDs from Terraform state..."
    
    export TGW_ID=$(terraform output -raw transit_gateway_id 2>/dev/null)
    
    # Get route table IDs - use AWS CLI to get actual IDs
    export CAMPUS_VPC=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.vpc_id')
    export CLINIC_VPC=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.vpc_id')
    export VPC_MAIN=$(terraform output -raw vpc_id 2>/dev/null)
    
    # Get route table IDs from AWS (more reliable)
    export CAMPUS_PUBLIC_RT=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$CAMPUS_VPC" "Name=tag:Name,Values=hospital-campus-1-public-rt" --query 'RouteTables[0].RouteTableId' --output text)
    export CAMPUS_PRIVATE_RT=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$CAMPUS_VPC" "Name=tag:Name,Values=hospital-campus-1-private-rt" --query 'RouteTables[0].RouteTableId' --output text)
    export CLINIC_PUBLIC_RT=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$CLINIC_VPC" "Name=tag:Name,Values=hospital-clinic-public-rt" --query 'RouteTables[0].RouteTableId' --output text)
    export CLINIC_PRIVATE_RT=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$CLINIC_VPC" "Name=tag:Name,Values=hospital-clinic-private-rt" --query 'RouteTables[0].RouteTableId' --output text)
    export MAIN_PRIVATE_RT=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC_MAIN" "Name=tag:Name,Values=private-route-table" --query 'RouteTables[0].RouteTableId' --output text)
    export MAIN_PUBLIC_RT=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC_MAIN" "Name=tag:Name,Values=server-monitoring-public-rt" --query 'RouteTables[0].RouteTableId' --output text)
    
    # Get TGW attachment IDs
    export TGW_ATTACH_CAMPUS=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.tgw_attachment_id')
    export TGW_ATTACH_CLINIC=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.tgw_attachment_id')
    export TGW_ATTACH_MAIN=$(terraform state show aws_ec2_transit_gateway_vpc_attachment.main 2>/dev/null | grep "^id " | awk '{print $3}' | tr -d '"')
    
    print_success "Resource IDs retrieved"
    echo ""
    echo -e "${CYAN}Transit Gateway:${NC} $TGW_ID"
    echo -e "${CYAN}Campus VPC:${NC} $CAMPUS_VPC (RT: $CAMPUS_PRIVATE_RT)"
    echo -e "${CYAN}Clinic VPC:${NC} $CLINIC_VPC (RT: $CLINIC_PRIVATE_RT)"
    echo -e "${CYAN}Main VPC:${NC} $VPC_MAIN (Private RT: $MAIN_PRIVATE_RT, Public RT: $MAIN_PUBLIC_RT)"
    echo ""
}

# Scenario 1: Remove TGW routes from hospital VPC route tables
scenario_1_remove_routes() {
    print_header "Scenario 1: Remove TGW Routes from Hospital VPCs"
    print_warning "This simulates a routing misconfiguration"
    echo ""
    echo "This will remove TGW routes from Hospital Campus and Clinic route tables."
    echo "Hospital clients will be unable to reach the main VPC."
    echo ""
    echo "Impact:"
    echo "  • Hospital Campus → Main VPC: ❌ BROKEN"
    echo "  • Hospital Clinic → Main VPC: ❌ BROKEN"
    echo "  • Synthetic tests will FAIL"
    echo "  • Network Path monitoring will show routing failure"
    echo ""
    read -p "Continue? (yes/no): " confirm
    
    if [ "$confirm" != "yes" ]; then
        print_info "Cancelled"
        return
    fi
    
    echo ""
    print_info "Removing TGW route from Campus Public RT ($CAMPUS_PUBLIC_RT)..."
    if aws ec2 delete-route --route-table-id $CAMPUS_PUBLIC_RT --destination-cidr-block 10.0.0.0/16 2>&1; then
        print_success "Campus Public RT route removed"
    else
        print_warning "Campus Public RT route may not exist or already removed"
    fi
    
    print_info "Removing TGW route from Campus Private RT ($CAMPUS_PRIVATE_RT)..."
    if aws ec2 delete-route --route-table-id $CAMPUS_PRIVATE_RT --destination-cidr-block 10.0.0.0/16 2>&1; then
        print_success "Campus Private RT route removed"
    else
        print_warning "Campus Private RT route may not exist or already removed"
    fi
    
    print_info "Removing TGW route from Clinic Public RT ($CLINIC_PUBLIC_RT)..."
    if aws ec2 delete-route --route-table-id $CLINIC_PUBLIC_RT --destination-cidr-block 10.0.0.0/16 2>&1; then
        print_success "Clinic Public RT route removed"
    else
        print_warning "Clinic Public RT route may not exist or already removed"
    fi
    
    print_info "Removing TGW route from Clinic Private RT ($CLINIC_PRIVATE_RT)..."
    if aws ec2 delete-route --route-table-id $CLINIC_PRIVATE_RT --destination-cidr-block 10.0.0.0/16 2>&1; then
        print_success "Clinic Private RT route removed"
    else
        print_warning "Clinic Private RT route may not exist or already removed"
    fi
    
    echo ""
    print_success "Routes removed! TGW outage simulated."
    echo ""
    print_info "Verify outage:"
    echo "  • Hospital clients can't reach 10.0.0.0/16"
    echo "  • Datadog synthetic tests should fail"
    echo "  • Network Path shows 'No route to host'"
    echo ""
    print_warning "To restore, run: ./simulate_tgw_outage.sh --restore-routes"
    echo "Or simply run: terraform apply"
}

# Scenario 2: Remove routes from Main VPC to Hospital VPCs
scenario_2_isolate_main_vpc() {
    print_header "Scenario 2: Isolate Main VPC from Hospital VPCs"
    print_warning "This simulates TGW routing issue from main VPC side"
    echo ""
    echo "This will remove routes to Hospital VPCs from Main VPC route tables."
    echo "Main VPC can't reach hospitals (but hospitals can try to reach main VPC)."
    echo ""
    echo "Impact:"
    echo "  • Main VPC → Hospital Campus: ❌ BROKEN"
    echo "  • Main VPC → Hospital Clinic: ❌ BROKEN"
    echo "  • Return traffic will fail (asymmetric routing)"
    echo "  • Hospital clients won't get responses from web server"
    echo ""
    read -p "Continue? (yes/no): " confirm
    
    if [ "$confirm" != "yes" ]; then
        print_info "Cancelled"
        return
    fi
    
    echo ""
    print_info "Removing routes from Main VPC PRIVATE route table ($MAIN_PRIVATE_RT)..."
    if aws ec2 delete-route --route-table-id $MAIN_PRIVATE_RT --destination-cidr-block 10.201.0.0/16 2>&1; then
        print_success "Private RT: Route to Campus VPC (10.201.0.0/16) removed"
    else
        print_warning "Private RT: Route may not exist or already removed"
    fi
    
    if aws ec2 delete-route --route-table-id $MAIN_PRIVATE_RT --destination-cidr-block 10.202.0.0/16 2>&1; then
        print_success "Private RT: Route to Clinic VPC (10.202.0.0/16) removed"
    else
        print_warning "Private RT: Route may not exist or already removed"
    fi
    
    echo ""
    print_info "Removing routes from Main VPC PUBLIC route table ($MAIN_PUBLIC_RT)..."
    if aws ec2 delete-route --route-table-id $MAIN_PUBLIC_RT --destination-cidr-block 10.201.0.0/16 2>&1; then
        print_success "Public RT: Route to Campus VPC (10.201.0.0/16) removed"
    else
        print_warning "Public RT: Route may not exist or already removed"
    fi
    
    if aws ec2 delete-route --route-table-id $MAIN_PUBLIC_RT --destination-cidr-block 10.202.0.0/16 2>&1; then
        print_success "Public RT: Route to Clinic VPC (10.202.0.0/16) removed"
    else
        print_warning "Public RT: Route may not exist or already removed"
    fi
    
    echo ""
    print_success "Routes removed! Main VPC isolated from hospitals."
    echo ""
    print_info "Verify outage:"
    echo "  • Web server (public subnet) can't send responses back to hospitals"
    echo "  • App/DB servers (private subnets) can't reach hospitals"
    echo "  • Creates asymmetric routing failure"
    echo ""
    print_warning "To restore, run: terraform apply"
}

# Scenario 3: Disable TGW attachments
scenario_3_disable_attachments() {
    print_header "Scenario 3: Disable Transit Gateway Attachments"
    print_warning "This simulates a TGW attachment failure"
    echo ""
    echo "This will DELETE TGW VPC attachments (most disruptive scenario)."
    echo "This fully disconnects VPCs from the Transit Gateway."
    echo ""
    echo "Impact:"
    echo "  • All TGW connectivity: ❌ COMPLETELY BROKEN"
    echo "  • Synthetic tests will FAIL immediately"
    echo "  • Network Path will show no route"
    echo ""
    print_error "⚠️  WARNING: This requires 'terraform apply' to restore!"
    echo ""
    read -p "Type 'DELETE' to confirm: " confirm
    
    if [ "$confirm" != "DELETE" ]; then
        print_info "Cancelled"
        return
    fi
    
    echo ""
    print_info "Deleting Campus TGW attachment..."
    aws ec2 delete-transit-gateway-vpc-attachment --transit-gateway-attachment-id $TGW_ATTACH_CAMPUS 2>/dev/null || true
    
    print_info "Deleting Clinic TGW attachment..."
    aws ec2 delete-transit-gateway-vpc-attachment --transit-gateway-attachment-id $TGW_ATTACH_CLINIC 2>/dev/null || true
    
    echo ""
    print_success "Attachments deleted! Complete TGW outage."
    echo ""
    print_error "To restore: terraform apply (this will recreate attachments)"
}

# Scenario 4: Simulate route poisoning by deleting broad route and removing specific access
scenario_4_blackhole_routes() {
    print_header "Scenario 4: Route Poisoning / Specific Route Failure"
    print_warning "This simulates incorrect routing or route poisoning"
    echo ""
    echo "This temporarily removes the broad /16 TGW route from ONE hospital."
    echo "Simulates what happens when a more specific (bad) route takes precedence."
    echo ""
    echo "Impact:"
    echo "  • Hospital Campus → Main VPC: ❌ BROKEN"
    echo "  • Hospital Clinic → Main VPC: ✅ Still works"
    echo "  • Demonstrates partial outage (one location affected)"
    echo ""
    echo "Note: AWS doesn't allow creating true 'blackhole' routes, so this"
    echo "      simulates route poisoning by removing the route from one hospital."
    echo ""
    read -p "Continue? (yes/no): " confirm
    
    if [ "$confirm" != "yes" ]; then
        print_info "Cancelled"
        return
    fi
    
    echo ""
    print_info "Removing TGW route from Campus ONLY (simulating route poisoning)..."
    if aws ec2 delete-route --route-table-id $CAMPUS_PRIVATE_RT --destination-cidr-block 10.0.0.0/16 2>&1; then
        print_success "Campus route removed - Campus hospital affected"
    else
        print_warning "Route may not exist or already removed"
    fi
    
    if aws ec2 delete-route --route-table-id $CAMPUS_PUBLIC_RT --destination-cidr-block 10.0.0.0/16 2>&1; then
        print_success "Campus public route removed"
    else
        print_warning "Route may not exist or already removed"
    fi
    
    echo ""
    print_success "Partial outage created!"
    echo ""
    print_info "Result:"
    echo "  • Campus Hospital: ❌ Cannot reach main VPC"
    echo "  • Clinic Hospital: ✅ Can still reach main VPC"
    echo "  • This simulates route poisoning affecting one location"
    echo ""
    print_warning "To restore, run: ./simulate_tgw_outage.sh --remove-blackhole"
    echo "Or run: terraform apply"
}

# Restore routes (Scenario 1)
restore_routes() {
    print_header "Restoring TGW Routes"
    
    print_info "Re-creating TGW routes via Terraform..."
    terraform apply -auto-approve -target=aws_route_table.hospital_campus_public
    terraform apply -auto-approve -target=aws_route_table.hospital_campus_private
    terraform apply -auto-approve -target=aws_route_table.hospital_clinic_public
    terraform apply -auto-approve -target=aws_route_table.hospital_clinic_private
    terraform apply -auto-approve -target=aws_route_table.private
    
    print_success "Routes restored!"
}

# Remove blackhole routes (restore campus routes)
remove_blackhole() {
    print_header "Restoring Campus Routes"
    
    print_info "Restoring routes via Terraform..."
    terraform apply -auto-approve \
        -target=aws_route_table.hospital_campus_public \
        -target=aws_route_table.hospital_campus_private > /dev/null 2>&1
    
    if [ $? -eq 0 ]; then
        print_success "Campus routes restored!"
    else
        print_error "Restore failed. Try: terraform apply"
    fi
}

# Scenario 5: Network bandwidth overload/congestion
scenario_5_bandwidth_overload() {
    print_header "Scenario 5: Network Bandwidth Overload/Congestion"
    print_warning "This simulates TGW bandwidth saturation"
    echo ""
    echo "This generates high-bandwidth traffic to overload the network path."
    echo "Causes performance degradation rather than complete failure."
    echo ""
    echo "Impact:"
    echo "  • High latency on network connections"
    echo "  • Packet loss due to buffer overflow"
    echo "  • Synthetic tests may timeout or show high response times"
    echo "  • Application becomes slow/unresponsive"
    echo ""
    echo "Methods:"
    echo "  1. iperf3 bandwidth flooding (best - precise control)"
    echo "  2. HTTP flood with parallel curl (moderate)"
    echo "  3. Ping flood with large packets (basic)"
    echo ""
    read -p "Enter method (1-3) or 'cancel': " method
    
    if [ "$method" = "cancel" ]; then
        print_info "Cancelled"
        return
    fi
    
    CAMPUS_IP=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.client_public_ip')
    CLINIC_IP=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.client_public_ip')
    WEB_SERVER_IP=$(terraform output -json web_server 2>/dev/null | jq -r '.private_ip')
    APP_SERVER_IP=$(terraform output -json app_server 2>/dev/null | jq -r '.private_ip')
    
    case $method in
        1)
            print_header "Method 1: iperf3 Bandwidth Flooding"
            echo ""
            echo "This will:"
            echo "  1. Install iperf3 on servers"
            echo "  2. Start iperf3 server on web/app servers"
            echo "  3. Launch multiple iperf3 clients from hospital instances"
            echo "  4. Saturate bandwidth to simulate congestion"
            echo ""
            read -p "Continue? (yes/no): " confirm
            if [ "$confirm" != "yes" ]; then
                print_info "Cancelled"
                return
            fi
            
            print_info "Installing iperf3 on servers (this may take 30-60 seconds)..."
            
            # Install on web server
            (timeout 120 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 -o ServerAliveInterval=5 \
                ec2-user@$(terraform output -json web_server | jq -r '.public_ip') \
                "sudo dnf install -y iperf3 2>/dev/null || sudo yum install -y iperf3" || \
                echo "Web server install timeout/failed") &
            PID1=$!
            
            # Install on app server
            (timeout 120 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 -o ServerAliveInterval=5 \
                ec2-user@$(terraform output -json app_server | jq -r '.public_ip') \
                "sudo dnf install -y iperf3 2>/dev/null || sudo yum install -y iperf3" || \
                echo "App server install timeout/failed") &
            PID2=$!
            
            # Install on hospital clients
            (timeout 120 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 -o ServerAliveInterval=5 \
                ec2-user@$CAMPUS_IP \
                "sudo dnf install -y iperf3 2>/dev/null || sudo yum install -y iperf3" || \
                echo "Campus install timeout/failed") &
            PID3=$!
            
            (timeout 120 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 -o ServerAliveInterval=5 \
                ec2-user@$CLINIC_IP \
                "sudo dnf install -y iperf3 2>/dev/null || sudo yum install -y iperf3" || \
                echo "Clinic install timeout/failed") &
            PID4=$!
            
            # Wait for all installations with progress indicator
            echo -n "  Installing"
            for pid in $PID1 $PID2 $PID3 $PID4; do
                wait $pid
                echo -n "."
            done
            echo ""
            print_success "iperf3 installed on all instances"
            
            print_info "Starting iperf3 servers on target instances..."
            
            # Start iperf3 server on web server (port 5201)
            timeout 30 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
                ec2-user@$(terraform output -json web_server | jq -r '.public_ip') \
                "nohup iperf3 -s -p 5201 > /tmp/iperf3-server.log 2>&1 &" || \
                print_warning "Web server iperf3 start may have failed"
            
            # Start iperf3 server on app server (port 5202)
            timeout 30 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
                ec2-user@$(terraform output -json app_server | jq -r '.public_ip') \
                "nohup iperf3 -s -p 5202 > /tmp/iperf3-server.log 2>&1 &" || \
                print_warning "App server iperf3 start may have failed"
            
            sleep 2
            print_success "iperf3 servers started"
            
            print_info "Launching bandwidth flood from hospital clients..."
            echo ""
            echo "Starting 8 parallel streams from each hospital..."
            echo "Each stream targets 100 Mbps (total ~800 Mbps per hospital)"
            echo ""
            
            # Campus floods web server (2 parallel streams - reduced for stability)
            for i in {1..2}; do
                timeout 30 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
                    ec2-user@$CAMPUS_IP \
                    "nohup iperf3 -c $WEB_SERVER_IP -p 5201 -t 300 -P 2 > /tmp/iperf3-flood-web-$i.log 2>&1 &" &
            done
            
            # Campus floods app server (2 parallel streams - reduced for stability)
            for i in {1..2}; do
                timeout 30 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
                    ec2-user@$CAMPUS_IP \
                    "nohup iperf3 -c $APP_SERVER_IP -p 5202 -t 300 -P 2 > /tmp/iperf3-flood-app-$i.log 2>&1 &" &
            done
            
            # Clinic floods web server (2 parallel streams - reduced for stability)
            for i in {1..2}; do
                timeout 30 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
                    ec2-user@$CLINIC_IP \
                    "nohup iperf3 -c $WEB_SERVER_IP -p 5201 -t 300 -P 2 > /tmp/iperf3-flood-web-$i.log 2>&1 &" &
            done
            
            # Clinic floods app server (2 parallel streams - reduced for stability)
            for i in {1..2}; do
                timeout 30 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
                    ec2-user@$CLINIC_IP \
                    "nohup iperf3 -c $APP_SERVER_IP -p 5202 -t 300 -P 2 > /tmp/iperf3-flood-app-$i.log 2>&1 &" &
            done
            
            # Wait for all background SSH commands to complete
            wait
            
            print_success "Bandwidth flood started! Running for 5 minutes..."
            echo ""
            print_warning "Network is now congested. Test your monitoring!"
            echo ""
            echo "To monitor:"
            echo "  ssh ec2-user@$CAMPUS_IP 'curl -w \"\\nTime: %{time_total}s\\n\" http://$WEB_SERVER_IP/health'"
            echo ""
            echo "To stop:"
            echo "  ./simulate_tgw_outage.sh --stop-flood"
            ;;
            
        2)
            print_header "Method 2: HTTP Flood"
            echo ""
            echo "This will launch continuous HTTP requests from hospital clients."
            echo "Uses a single SSH connection per hospital to avoid overwhelming SSH."
            echo ""
            echo "Intensity levels:"
            echo "  1 - Light   (10 parallel curls)"
            echo "  2 - Medium  (25 parallel curls)"
            echo "  3 - Heavy   (50 parallel curls)"
            echo ""
            read -p "Enter intensity level (1-3): " intensity
            
            case $intensity in
                1) num_curls=10; intensity_name="Light" ;;
                2) num_curls=25; intensity_name="Medium" ;;
                3) num_curls=50; intensity_name="Heavy" ;;
                *) num_curls=10; intensity_name="Light" ;;
            esac
            
            print_info "Starting $intensity_name HTTP flood ($num_curls parallel requests per hospital)..."
            
            # Start HTTP flood on Campus (single SSH connection)
            timeout 30 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
                ec2-user@$CAMPUS_IP \
                "nohup bash -c 'while true; do for i in {1..$num_curls}; do curl -s -m 2 http://$WEB_SERVER_IP/health > /dev/null 2>&1 & done; sleep 0.5; done' > /tmp/http_flood.log 2>&1 &" &
            
            # Start HTTP flood on Clinic (single SSH connection)
            timeout 30 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
                ec2-user@$CLINIC_IP \
                "nohup bash -c 'while true; do for i in {1..$num_curls}; do curl -s -m 2 http://$WEB_SERVER_IP/health > /dev/null 2>&1 & done; sleep 0.5; done' > /tmp/http_flood.log 2>&1 &" &
            
            # Wait for SSH commands to complete
            wait
            
            sleep 2
            
            print_success "HTTP flood started with $intensity_name intensity!"
            echo ""
            print_info "Flood details:"
            echo "  • Campus: $num_curls parallel requests every 0.5s"
            echo "  • Clinic: $num_curls parallel requests every 0.5s"
            echo "  • Target: Web server /health endpoint"
            echo ""
            print_warning "Monitor application response times in Datadog"
            echo ""
            echo "To stop:"
            echo "  ./simulate_tgw_outage.sh --stop-flood"
            ;;
            
        3)
            print_header "Method 3: Ping Flood"
            echo ""
            echo "This will send continuous ping with large packets."
            echo ""
            read -p "Continue? (yes/no): " confirm
            if [ "$confirm" != "yes" ]; then
                print_info "Cancelled"
                return
            fi
            
            print_info "Launching ping flood with 1400-byte packets..."
            
            # Campus ping flood to web server
            ssh -o StrictHostKeyChecking=no ec2-user@$CAMPUS_IP \
                "nohup ping -f -s 1400 $WEB_SERVER_IP > /tmp/ping_flood_web.log 2>&1 &" &
            
            # Campus ping flood to app server
            ssh -o StrictHostKeyChecking=no ec2-user@$CAMPUS_IP \
                "nohup ping -f -s 1400 $APP_SERVER_IP > /tmp/ping_flood_app.log 2>&1 &" &
            
            # Clinic ping flood to web server
            ssh -o StrictHostKeyChecking=no ec2-user@$CLINIC_IP \
                "nohup ping -f -s 1400 $WEB_SERVER_IP > /tmp/ping_flood_web.log 2>&1 &" &
            
            # Clinic ping flood to app server
            ssh -o StrictHostKeyChecking=no ec2-user@$CLINIC_IP \
                "nohup ping -f -s 1400 $APP_SERVER_IP > /tmp/ping_flood_app.log 2>&1 &" &
            
            print_success "Ping flood started!"
            echo ""
            print_warning "ICMP flood active. May not saturate bandwidth as effectively as iperf3."
            echo ""
            echo "To stop:"
            echo "  ./simulate_tgw_outage.sh --stop-flood"
            ;;
            
        *)
            print_error "Invalid method"
            return
            ;;
    esac
    
    echo ""
    print_info "Check Datadog for:"
    echo "  • Increased latency on synthetic tests"
    echo "  • Higher response times on HTTP tests"
    echo "  • Possible timeouts on slower connections"
    echo "  • Network metrics showing high bandwidth usage"
}

# Stop bandwidth flood
stop_flood() {
    print_header "Stopping Bandwidth Flood"
    
    CAMPUS_IP=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.client_public_ip')
    CLINIC_IP=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.client_public_ip')
    WEB_PUBLIC=$(terraform output -json web_server 2>/dev/null | jq -r '.public_ip')
    APP_PUBLIC=$(terraform output -json app_server 2>/dev/null | jq -r '.public_ip')
    
    print_info "Killing iperf3 clients on hospital instances..."
    timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CAMPUS_IP "sudo pkill -9 iperf3" 2>/dev/null || true
    timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CLINIC_IP "sudo pkill -9 iperf3" 2>/dev/null || true
    
    print_info "Killing HTTP flood processes..."
    timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CAMPUS_IP "sudo pkill -9 -f 'curl.*health'; sudo pkill -9 -f 'http_flood'" 2>/dev/null || true
    timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CLINIC_IP "sudo pkill -9 -f 'curl.*health'; sudo pkill -9 -f 'http_flood'" 2>/dev/null || true
    
    print_info "Killing ping flood processes..."
    timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CAMPUS_IP "sudo pkill -9 ping" 2>/dev/null || true
    timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CLINIC_IP "sudo pkill -9 ping" 2>/dev/null || true
    
    print_info "Stopping iperf3 servers..."
    timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$WEB_PUBLIC "sudo pkill -9 iperf3" 2>/dev/null || true
    timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$APP_PUBLIC "sudo pkill -9 iperf3" 2>/dev/null || true
    
    print_success "All flood processes stopped!"
    echo ""
    print_info "Network should return to normal. Monitor Datadog for recovery."
}

# Test connectivity
test_connectivity() {
    print_header "Testing Connectivity"
    
    CAMPUS_IP=$(terraform output -json hospital_campus 2>/dev/null | jq -r '.client_public_ip')
    CLINIC_IP=$(terraform output -json hospital_clinic 2>/dev/null | jq -r '.client_public_ip')
    WEB_SERVER_IP=$(terraform output -json web_server 2>/dev/null | jq -r '.private_ip')
    
    echo "Testing Transit Gateway connectivity from both hospitals to web server..."
    echo ""
    echo -e "${CYAN}Target: Web Server ($WEB_SERVER_IP)${NC}"
    echo -e "${CYAN}Source: Campus ($CAMPUS_IP) & Clinic ($CLINIC_IP)${NC}"
    echo ""
    
    local failed=0
    
    # Test 1: Campus → Web Server (ICMP)
    echo -e "${BLUE}━━━ Test 1: Hospital Campus → Web Server (ICMP) ━━━${NC}"
    if timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CAMPUS_IP \
        "ping -c 3 -W 2 $WEB_SERVER_IP" > /dev/null 2>&1; then
        print_success "Campus → Web Server: ICMP OK (ping successful)"
    else
        print_error "Campus → Web Server: ICMP FAILED (no route or network unreachable)"
        failed=$((failed + 1))
    fi
    
    # Test 2: Campus → Web Server (HTTP)
    echo -e "${BLUE}━━━ Test 2: Hospital Campus → Web Server (HTTP) ━━━${NC}"
    if timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CAMPUS_IP \
        "curl -sf -m 5 http://$WEB_SERVER_IP/health" > /dev/null 2>&1; then
        print_success "Campus → Web Server: HTTP OK (/health endpoint responding)"
    else
        print_error "Campus → Web Server: HTTP FAILED (connection timeout or refused)"
        failed=$((failed + 1))
    fi
    
    # Test 3: Campus → Web Server (Full Page Load)
    echo -e "${BLUE}━━━ Test 3: Hospital Campus → Web Server (Full Page) ━━━${NC}"
    if timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CAMPUS_IP \
        "curl -sf -m 5 http://$WEB_SERVER_IP/ | head -1" > /dev/null 2>&1; then
        print_success "Campus → Web Server: Application OK (homepage loads)"
    else
        print_error "Campus → Web Server: Application FAILED"
        failed=$((failed + 1))
    fi
    
    echo ""
    
    # Test 4: Clinic → Web Server (ICMP)
    echo -e "${BLUE}━━━ Test 4: Hospital Clinic → Web Server (ICMP) ━━━${NC}"
    if timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CLINIC_IP \
        "ping -c 3 -W 2 $WEB_SERVER_IP" > /dev/null 2>&1; then
        print_success "Clinic → Web Server: ICMP OK (ping successful)"
    else
        print_error "Clinic → Web Server: ICMP FAILED (no route or network unreachable)"
        failed=$((failed + 1))
    fi
    
    # Test 5: Clinic → Web Server (HTTP)
    echo -e "${BLUE}━━━ Test 5: Hospital Clinic → Web Server (HTTP) ━━━${NC}"
    if timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CLINIC_IP \
        "curl -sf -m 5 http://$WEB_SERVER_IP/health" > /dev/null 2>&1; then
        print_success "Clinic → Web Server: HTTP OK (/health endpoint responding)"
    else
        print_error "Clinic → Web Server: HTTP FAILED (connection timeout or refused)"
        failed=$((failed + 1))
    fi
    
    # Test 6: Clinic → Web Server (Full Page Load)
    echo -e "${BLUE}━━━ Test 6: Hospital Clinic → Web Server (Full Page) ━━━${NC}"
    if timeout 10 ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CLINIC_IP \
        "curl -sf -m 5 http://$WEB_SERVER_IP/ | head -1" > /dev/null 2>&1; then
        print_success "Clinic → Web Server: Application OK (homepage loads)"
    else
        print_error "Clinic → Web Server: Application FAILED"
        failed=$((failed + 1))
    fi
    
    # Summary
    echo ""
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    if [ $failed -eq 0 ]; then
        print_success "All connectivity tests PASSED (6/6)"
        echo ""
        print_info "Network Status: ✅ HEALTHY - Transit Gateway connectivity working"
        echo ""
        echo "Both hospitals can access the web server through TGW."
        return 0
    elif [ $failed -eq 6 ]; then
        print_error "All connectivity tests FAILED (0/6)"
        echo ""
        print_warning "Network Status: ❌ COMPLETE OUTAGE - Transit Gateway connectivity broken"
        echo ""
        echo "This is expected if you ran an outage scenario."
        echo "To restore: ./simulate_tgw_outage.sh --restore-routes"
        return 1
    elif [ $failed -eq 3 ]; then
        print_warning "Half of connectivity tests FAILED (3/6 passed)"
        echo ""
        print_warning "Network Status: ⚠️  ONE HOSPITAL AFFECTED - Partial outage"
        echo ""
        if ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@$CAMPUS_IP \
            "ping -c 1 -W 1 $WEB_SERVER_IP" > /dev/null 2>&1; then
            echo "Campus: ✅ Working | Clinic: ❌ Broken"
        else
            echo "Campus: ❌ Broken | Clinic: ✅ Working"
        fi
        return 1
    else
        print_warning "Some connectivity tests FAILED ($((6 - failed))/6 passed)"
        echo ""
        print_warning "Network Status: ⚠️  PARTIAL DEGRADATION - Check connectivity details above"
        return 1
    fi
}

# Show menu
show_menu() {
    print_header "Transit Gateway Outage Simulation"
    
    echo "Choose an outage scenario to simulate:"
    echo ""
    echo -e "  ${GREEN}1${NC}) Remove TGW routes from Hospital VPCs"
    echo -e "     ${BLUE}(Simulates routing misconfiguration - Easy to restore)${NC}"
    echo ""
    echo -e "  ${GREEN}2${NC}) Remove routes from Main VPC to Hospitals"
    echo -e "     ${BLUE}(Simulates asymmetric routing issue)${NC}"
    echo ""
    echo -e "  ${GREEN}3${NC}) Delete TGW Attachments"
    echo -e "     ${RED}(Most disruptive - Requires terraform apply to restore)${NC}"
    echo ""
    echo -e "  ${GREEN}4${NC}) Create blackhole routes"
    echo -e "     ${BLUE}(Simulates specific route poisoning)${NC}"
    echo ""
    echo -e "  ${GREEN}5${NC}) Network bandwidth overload/congestion 🔥"
    echo -e "     ${YELLOW}(Simulates TGW saturation - causes performance degradation)${NC}"
    echo ""
    echo -e "  ${YELLOW}r${NC}) Restore routes (undo scenario 1 or 2)"
    echo -e "  ${YELLOW}b${NC}) Remove blackhole routes (undo scenario 4)"
    echo -e "  ${YELLOW}s${NC}) Stop bandwidth flood (undo scenario 5)"
    echo -e "  ${YELLOW}t${NC}) Test connectivity"
    echo -e "  ${YELLOW}q${NC}) Quit"
    echo ""
    read -p "Enter choice: " choice
    
    case $choice in
        1) get_resource_ids && scenario_1_remove_routes ;;
        2) get_resource_ids && scenario_2_isolate_main_vpc ;;
        3) get_resource_ids && scenario_3_disable_attachments ;;
        4) get_resource_ids && scenario_4_blackhole_routes ;;
        5) scenario_5_bandwidth_overload ;;
        r|R) get_resource_ids && restore_routes ;;
        b|B) get_resource_ids && remove_blackhole ;;
        s|S) stop_flood ;;
        t|T) test_connectivity ;;
        q|Q) print_info "Exiting"; exit 0 ;;
        *) print_error "Invalid choice"; show_menu ;;
    esac
}

# Handle command line arguments
case "${1:-}" in
    --scenario1) get_resource_ids && scenario_1_remove_routes ;;
    --scenario2) get_resource_ids && scenario_2_isolate_main_vpc ;;
    --scenario3) get_resource_ids && scenario_3_disable_attachments ;;
    --scenario4) get_resource_ids && scenario_4_blackhole_routes ;;
    --scenario5) scenario_5_bandwidth_overload ;;
    --restore-routes) get_resource_ids && restore_routes ;;
    --remove-blackhole) get_resource_ids && remove_blackhole ;;
    --stop-flood) stop_flood ;;
    --test) test_connectivity ;;
    --help|-h)
        print_header "Transit Gateway Outage Simulation Script"
        echo "Usage: $0 [OPTION]"
        echo ""
        echo "Options:"
        echo "  --scenario1         Remove TGW routes from hospital VPCs"
        echo "  --scenario2         Remove routes from Main VPC"
        echo "  --scenario3         Delete TGW attachments (DESTRUCTIVE)"
        echo "  --scenario4         Create blackhole routes"
        echo "  --scenario5         Network bandwidth overload/congestion"
        echo "  --restore-routes    Restore all TGW routes"
        echo "  --remove-blackhole  Remove blackhole routes"
        echo "  --stop-flood        Stop bandwidth flood"
        echo "  --test              Test connectivity"
        echo "  --help, -h          Show this help"
        echo ""
        echo "Interactive mode: Run without arguments"
        ;;
    *)
        show_menu
        ;;
esac

