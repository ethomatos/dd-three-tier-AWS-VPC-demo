# ═══════════════════════════════════════════════════════════════════════════
# Hospital VPCs - Simulating On-Premise Hospital Locations
# ═══════════════════════════════════════════════════════════════════════════
#
# This file creates two separate VPCs to simulate hospital campuses that need
# to connect to the main workload VPC through the Transit Gateway.
#
# Architecture:
#   Hospital VPC 1 (10.201.0.0/16) → Transit Gateway → Main VPC (10.0.0.0/16)
#   Hospital VPC 2 (10.202.0.0/16) → Transit Gateway → Main VPC (10.0.0.0/16)
#
# Each Hospital VPC contains:
#   - Public subnet (for bastion/NAT)
#   - Private subnet (for test client instances)
#   - Internet Gateway (for outbound internet access)
#   - NAT Gateway (for private instances to reach internet)
#   - Test client EC2 instances (to simulate hospital users)
#   - Security groups
#
# ═══════════════════════════════════════════════════════════════════════════

# ═══════════════════════════════════════════════════════════════════════════
# Hospital Campus VPC
# ═══════════════════════════════════════════════════════════════════════════

resource "aws_vpc" "hospital_campus" {
  cidr_block           = "10.201.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name        = "hospital-campus-vpc"
    Location    = "Hospital Campus"
    Environment = var.environment
  }
}

# Internet Gateway for Hospital VPC 1
resource "aws_internet_gateway" "hospital_campus" {
  vpc_id = aws_vpc.hospital_campus.id

  tags = {
    Name     = "hospital-campus-1-igw"
    Location = "Main Campus"
  }
}

# Public Subnet for Hospital VPC 1
resource "aws_subnet" "hospital_campus_public" {
  vpc_id                  = aws_vpc.hospital_campus.id
  cidr_block              = "10.201.1.0/24"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = {
    Name     = "hospital-campus-1-public-subnet"
    Location = "Main Campus"
    Type     = "Public"
  }
}

# Private Subnet for Hospital VPC 1
resource "aws_subnet" "hospital_campus_private" {
  vpc_id            = aws_vpc.hospital_campus.id
  cidr_block        = "10.201.10.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name     = "hospital-campus-1-private-subnet"
    Location = "Main Campus"
    Type     = "Private"
  }
}

# Elastic IP for NAT Gateway - Hospital VPC 1
resource "aws_eip" "hospital_campus_nat" {
  domain = "vpc"

  tags = {
    Name     = "hospital-campus-1-nat-eip"
    Location = "Main Campus"
  }

  depends_on = [aws_internet_gateway.hospital_campus]
}

# NAT Gateway for Hospital VPC 1
resource "aws_nat_gateway" "hospital_campus" {
  allocation_id = aws_eip.hospital_campus_nat.id
  subnet_id     = aws_subnet.hospital_campus_public.id

  tags = {
    Name     = "hospital-campus-1-nat"
    Location = "Main Campus"
  }

  depends_on = [aws_internet_gateway.hospital_campus]
}

# Public Route Table for Hospital VPC 1
resource "aws_route_table" "hospital_campus_public" {
  vpc_id = aws_vpc.hospital_campus.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.hospital_campus.id
  }

  # Route to Main VPC through Transit Gateway
  route {
    cidr_block         = var.vpc_cidr
    transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  }

  tags = {
    Name     = "hospital-campus-1-public-rt"
    Location = "Main Campus"
  }

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.hospital_campus]
}

# Private Route Table for Hospital VPC 1
resource "aws_route_table" "hospital_campus_private" {
  vpc_id = aws_vpc.hospital_campus.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.hospital_campus.id
  }

  # Route to Main VPC through Transit Gateway
  route {
    cidr_block         = var.vpc_cidr
    transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  }

  tags = {
    Name     = "hospital-campus-1-private-rt"
    Location = "Main Campus"
  }

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.hospital_campus]
}

# Route Table Associations - Hospital VPC 1
resource "aws_route_table_association" "hospital_campus_public" {
  subnet_id      = aws_subnet.hospital_campus_public.id
  route_table_id = aws_route_table.hospital_campus_public.id
}

resource "aws_route_table_association" "hospital_campus_private" {
  subnet_id      = aws_subnet.hospital_campus_private.id
  route_table_id = aws_route_table.hospital_campus_private.id
}

# Transit Gateway Attachment - Hospital VPC 1
resource "aws_ec2_transit_gateway_vpc_attachment" "hospital_campus" {
  subnet_ids         = [aws_subnet.hospital_campus_private.id]
  transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  vpc_id             = aws_vpc.hospital_campus.id

  tags = {
    Name     = "hospital-campus-1-tgw-attachment"
    Location = "Main Campus"
  }
}

# Security Group for Hospital VPC 1 Test Clients
resource "aws_security_group" "hospital_campus_client" {
  name        = "hospital-campus-1-client-sg"
  description = "Security group for Hospital Campus 1 test client instances"
  vpc_id      = aws_vpc.hospital_campus.id

  # Outbound to Main VPC
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  # SSH from anywhere (for management)
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.my_ip_cidr]
    description = "SSH from home IP"
  }

  # ICMP for testing
  ingress {
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = ["10.0.0.0/8"]
    description = "ICMP from private networks"
  }

  tags = {
    Name     = "hospital-campus-1-client-sg"
    Location = "Main Campus"
  }
}

# Test Client Instance - Hospital Campus
resource "aws_instance" "hospital_campus_client" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.hospital_campus_public.id
  vpc_security_group_ids      = [aws_security_group.hospital_campus_client.id]
  key_name                    = var.key_name
  associate_public_ip_address = true

  user_data = <<-EOF
#!/bin/bash
set -e

# Common setup function
common_setup() {
    # Update system
    if command -v dnf &> /dev/null; then
        dnf update -y
        # Use --skip-broken to avoid curl-minimal conflicts
        dnf install -y --skip-broken wget telnet bind-utils docker || true
    elif command -v yum &> /dev/null; then
        yum update -y
        # Use --skip-broken to avoid curl-minimal conflicts
        yum install -y --skip-broken wget telnet bind-utils docker || true
    elif command -v apt-get &> /dev/null; then
        apt-get update -y
        apt-get upgrade -y
        apt-get install -y curl wget telnet dnsutils docker.io
    fi

    # Start and enable Docker
    systemctl enable docker
    systemctl start docker
    
    # Install Datadog agent
    echo "Installing Datadog agent..."
    DD_API_KEY="${var.datadog_api_key}" \
    DD_SITE="${var.datadog_site}" \
    DD_APM_INSTRUMENTATION_ENABLED=host \
    DD_REMOTE_UPDATES=true \
    DD_ENV="${var.datadog_env}" \
    DD_APM_INSTRUMENTATION_LIBRARIES=java:1,python:3 \
    DD_TAGS="env:${var.datadog_env},availability:true,performance:true,ddmonitor:true,location:campus" \
    bash -c "$(curl -L https://install.datadoghq.com/scripts/install_script_agent7.sh)"
    
    # Add dd-agent to systemd-journal group for log access
    usermod -a -G systemd-journal dd-agent
    
    echo "Datadog agent installation complete"
}

common_setup

# Add unified service tagging (service + location)
# Modify the inline tags list to add service and location tags
echo "=== Adding Unified Service Tags ==="
sed -i "s/tags: \[/tags: ['service:synthetics-campus', 'location:campus', /" /etc/datadog-agent/datadog.yaml
systemctl restart datadog-agent

# Enable Datadog Network Path Feature
echo "=== Configuring Datadog Network Path ==="

# 1. Enable traceroute in system-probe (idempotent - only add if not present)
if ! sudo grep -q "^traceroute:" /etc/datadog-agent/system-probe.yaml 2>/dev/null; then
  echo "Enabling traceroute module in system-probe.yaml..."
  sudo tee -a /etc/datadog-agent/system-probe.yaml > /dev/null << 'EOPROBE'

# Network Path - Traceroute Module
traceroute:
  enabled: true
EOPROBE
  echo "✓ Traceroute module enabled"
else
  echo "⚠ Traceroute already configured, skipping"
fi

# 2. Configure Network Path to monitor web server
sudo mkdir -p /etc/datadog-agent/conf.d/network_path.d
sudo tee /etc/datadog-agent/conf.d/network_path.d/conf.yaml > /dev/null << 'EOPATH'
init_config:
  min_collection_interval: 60

instances:
  - hostname: ${aws_instance.web_server.private_ip}
    port: 80
    protocol: TCP
    min_collection_interval: 120
    tags:
      - "env:hss"
      - "location:campus"
      - "target:web-server"
      - "monitor:network-path"
EOPATH

# Restart system-probe and agent
echo "Restarting Datadog system-probe and agent..."
sudo systemctl restart datadog-agent-sysprobe
sudo systemctl restart datadog-agent

echo "✓ Network Path configured to monitor web server at ${aws_instance.web_server.private_ip}:80"

# Install Datadog Synthetic Private Location Worker
echo "=== Installing Datadog Synthetic Private Location Worker ==="

# Create directory for worker configuration
mkdir -p /opt/datadog-synthetic
chmod 755 /opt/datadog-synthetic

# Write the private location configuration to a JSON file
cat > /opt/datadog-synthetic/worker-config.json <<'CONFIGEOF'
${datadog_synthetics_private_location.hospital_campus.config}
CONFIGEOF

chmod 644 /opt/datadog-synthetic/worker-config.json

# Create systemd service for synthetic worker
cat > /etc/systemd/system/datadog-synthetic-worker.service <<'SERVICEEOF'
[Unit]
Description=Datadog Synthetic Private Location Worker
After=docker.service
Requires=docker.service

[Service]
Type=simple
Restart=always
RestartSec=10
ExecStartPre=-/usr/bin/docker stop datadog-synthetics-worker
ExecStartPre=-/usr/bin/docker rm datadog-synthetics-worker
ExecStart=/usr/bin/docker run --name datadog-synthetics-worker \
  --rm \
  -v /var/run/docker.sock:/var/run/docker.sock:ro \
  -v /opt/datadog-synthetic/worker-config.json:/etc/datadog/synthetics-check-runner.json:ro \
  -e DATADOG_API_KEY=${var.datadog_api_key} \
  -e DATADOG_SITE=${var.datadog_site} \
  datadog/synthetics-private-location-worker:latest
ExecStop=/usr/bin/docker stop datadog-synthetics-worker

[Install]
WantedBy=multi-user.target
SERVICEEOF

# Enable and start the synthetic worker service
systemctl daemon-reload
systemctl enable datadog-synthetic-worker
systemctl start datadog-synthetic-worker

echo "Datadog Synthetic Worker installed and started"
echo "Worker Location: Hospital Campus"
echo "Configuration file: /opt/datadog-synthetic/worker-config.json"

# Create test script for connectivity
cat > /home/ec2-user/test_connectivity.sh <<'SCRIPT'
#!/bin/bash
echo "=== Testing Connectivity from Hospital Campus ==="
echo ""
echo "Web Server: ${aws_instance.web_server.private_ip}"
echo "App Server: ${aws_instance.app_server.private_ip}"
echo "DB Server:  ${aws_instance.db_server.private_ip}"
echo ""
echo "Testing ICMP (ping)..."
ping -c 3 ${aws_instance.web_server.private_ip}
echo ""
echo "Testing HTTP..."
curl -s http://${aws_instance.web_server.private_ip} | head -10
echo ""
echo "Testing App Server..."
curl -s http://${aws_instance.app_server.private_ip}:8000 | head -10
SCRIPT

chmod +x /home/ec2-user/test_connectivity.sh
chown ec2-user:ec2-user /home/ec2-user/test_connectivity.sh

echo "Hospital Campus test client setup complete!" > /var/log/user-data-complete
EOF

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 30
    delete_on_termination = true
    encrypted             = true
  }

  tags = {
    Name        = "hospital-campus-client"
    Location    = "Hospital Campus"
    Role        = "Test Client"
    Environment = var.environment
  }
}

# ═══════════════════════════════════════════════════════════════════════════
# Hospital Clinic VPC
# ═══════════════════════════════════════════════════════════════════════════

resource "aws_vpc" "hospital_clinic" {
  cidr_block           = "10.202.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name        = "hospital-clinic-vpc"
    Location    = "Clinic"
    Environment = var.environment
  }
}

# Internet Gateway for Hospital VPC 2
resource "aws_internet_gateway" "hospital_clinic" {
  vpc_id = aws_vpc.hospital_clinic.id

  tags = {
    Name     = "hospital-clinic-igw"
    Location = "Clinic"
  }
}

# Public Subnet for Hospital VPC 2
resource "aws_subnet" "hospital_clinic_public" {
  vpc_id                  = aws_vpc.hospital_clinic.id
  cidr_block              = "10.202.1.0/24"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = {
    Name     = "hospital-clinic-public-subnet"
    Location = "Clinic"
    Type     = "Public"
  }
}

# Private Subnet for Hospital VPC 2
resource "aws_subnet" "hospital_clinic_private" {
  vpc_id            = aws_vpc.hospital_clinic.id
  cidr_block        = "10.202.10.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name     = "hospital-clinic-private-subnet"
    Location = "Clinic"
    Type     = "Private"
  }
}

# Elastic IP for NAT Gateway - Hospital VPC 2
resource "aws_eip" "hospital_clinic_nat" {
  domain = "vpc"

  tags = {
    Name     = "hospital-clinic-nat-eip"
    Location = "Clinic"
  }

  depends_on = [aws_internet_gateway.hospital_clinic]
}

# NAT Gateway for Hospital VPC 2
resource "aws_nat_gateway" "hospital_clinic" {
  allocation_id = aws_eip.hospital_clinic_nat.id
  subnet_id     = aws_subnet.hospital_clinic_public.id

  tags = {
    Name     = "hospital-clinic-nat"
    Location = "Clinic"
  }

  depends_on = [aws_internet_gateway.hospital_clinic]
}

# Public Route Table for Hospital VPC 2
resource "aws_route_table" "hospital_clinic_public" {
  vpc_id = aws_vpc.hospital_clinic.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.hospital_clinic.id
  }

  # Route to Main VPC through Transit Gateway
  route {
    cidr_block         = var.vpc_cidr
    transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  }

  tags = {
    Name     = "hospital-clinic-public-rt"
    Location = "Clinic"
  }

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.hospital_clinic]
}

# Private Route Table for Hospital VPC 2
resource "aws_route_table" "hospital_clinic_private" {
  vpc_id = aws_vpc.hospital_clinic.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.hospital_clinic.id
  }

  # Route to Main VPC through Transit Gateway
  route {
    cidr_block         = var.vpc_cidr
    transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  }

  tags = {
    Name     = "hospital-clinic-private-rt"
    Location = "Clinic"
  }

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.hospital_clinic]
}

# Route Table Associations - Hospital VPC 2
resource "aws_route_table_association" "hospital_clinic_public" {
  subnet_id      = aws_subnet.hospital_clinic_public.id
  route_table_id = aws_route_table.hospital_clinic_public.id
}

resource "aws_route_table_association" "hospital_clinic_private" {
  subnet_id      = aws_subnet.hospital_clinic_private.id
  route_table_id = aws_route_table.hospital_clinic_private.id
}

# Transit Gateway Attachment - Hospital VPC 2
resource "aws_ec2_transit_gateway_vpc_attachment" "hospital_clinic" {
  subnet_ids         = [aws_subnet.hospital_clinic_private.id]
  transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  vpc_id             = aws_vpc.hospital_clinic.id

  tags = {
    Name     = "hospital-clinic-tgw-attachment"
    Location = "Clinic"
  }
}

# Security Group for Hospital VPC 2 Test Clients
resource "aws_security_group" "hospital_clinic_client" {
  name        = "hospital-clinic-client-sg"
  description = "Security group for Hospital Clinic test client instances"
  vpc_id      = aws_vpc.hospital_clinic.id

  # Outbound to Main VPC
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  # SSH from anywhere (for management)
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.my_ip_cidr]
    description = "SSH from home IP"
  }

  # ICMP for testing
  ingress {
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = ["10.0.0.0/8"]
    description = "ICMP from private networks"
  }

  tags = {
    Name     = "hospital-clinic-client-sg"
    Location = "Clinic"
  }
}

# Test Client Instance - Hospital Clinic
resource "aws_instance" "hospital_clinic_client" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.hospital_clinic_public.id
  vpc_security_group_ids      = [aws_security_group.hospital_clinic_client.id]
  key_name                    = var.key_name
  associate_public_ip_address = true

  user_data = <<-EOF
#!/bin/bash
set -e

# Common setup function
common_setup() {
    # Update system
    if command -v dnf &> /dev/null; then
        dnf update -y
        # Use --skip-broken to avoid curl-minimal conflicts
        dnf install -y --skip-broken wget telnet bind-utils docker || true
    elif command -v yum &> /dev/null; then
        yum update -y
        # Use --skip-broken to avoid curl-minimal conflicts
        yum install -y --skip-broken wget telnet bind-utils docker || true
    elif command -v apt-get &> /dev/null; then
        apt-get update -y
        apt-get upgrade -y
        apt-get install -y curl wget telnet dnsutils docker.io
    fi

    # Start and enable Docker
    systemctl enable docker
    systemctl start docker
    
    # Install Datadog agent
    echo "Installing Datadog agent..."
    DD_API_KEY="${var.datadog_api_key}" \
    DD_SITE="${var.datadog_site}" \
    DD_APM_INSTRUMENTATION_ENABLED=host \
    DD_REMOTE_UPDATES=true \
    DD_ENV="${var.datadog_env}" \
    DD_APM_INSTRUMENTATION_LIBRARIES=java:1,python:3 \
    DD_TAGS="env:${var.datadog_env},availability:true,performance:true,ddmonitor:true,location:clinic" \
    bash -c "$(curl -L https://install.datadoghq.com/scripts/install_script_agent7.sh)"
    
    # Add dd-agent to systemd-journal group for log access
    usermod -a -G systemd-journal dd-agent
    
    echo "Datadog agent installation complete"
}

common_setup

# Add unified service tagging (service + location)
# Modify the inline tags list to add service and location tags
echo "=== Adding Unified Service Tags ==="
sed -i "s/tags: \[/tags: ['service:synthetics-clinic', 'location:clinic', /" /etc/datadog-agent/datadog.yaml
systemctl restart datadog-agent

# Enable Datadog Network Path Feature
echo "=== Configuring Datadog Network Path ==="

# 1. Enable traceroute in system-probe (idempotent - only add if not present)
if ! sudo grep -q "^traceroute:" /etc/datadog-agent/system-probe.yaml 2>/dev/null; then
  echo "Enabling traceroute module in system-probe.yaml..."
  sudo tee -a /etc/datadog-agent/system-probe.yaml > /dev/null << 'EOPROBE'

# Network Path - Traceroute Module
traceroute:
  enabled: true
EOPROBE
  echo "✓ Traceroute module enabled"
else
  echo "⚠ Traceroute already configured, skipping"
fi

# 2. Configure Network Path to monitor web server
sudo mkdir -p /etc/datadog-agent/conf.d/network_path.d
sudo tee /etc/datadog-agent/conf.d/network_path.d/conf.yaml > /dev/null << 'EOPATH'
init_config:
  min_collection_interval: 60

instances:
  - hostname: ${aws_instance.web_server.private_ip}
    port: 80
    protocol: TCP
    min_collection_interval: 120
    tags:
      - "env:hss"
      - "location:clinic"
      - "target:web-server"
      - "monitor:network-path"
EOPATH

# Restart system-probe and agent
echo "Restarting Datadog system-probe and agent..."
sudo systemctl restart datadog-agent-sysprobe
sudo systemctl restart datadog-agent

echo "✓ Network Path configured to monitor web server at ${aws_instance.web_server.private_ip}:80"

# Install Datadog Synthetic Private Location Worker
echo "=== Installing Datadog Synthetic Private Location Worker ==="

# Create directory for worker configuration
mkdir -p /opt/datadog-synthetic
chmod 755 /opt/datadog-synthetic

# Write the private location configuration to a JSON file
cat > /opt/datadog-synthetic/worker-config.json <<'CONFIGEOF'
${datadog_synthetics_private_location.hospital_clinic.config}
CONFIGEOF

chmod 644 /opt/datadog-synthetic/worker-config.json

# Create systemd service for synthetic worker
cat > /etc/systemd/system/datadog-synthetic-worker.service <<'SERVICEEOF'
[Unit]
Description=Datadog Synthetic Private Location Worker
After=docker.service
Requires=docker.service

[Service]
Type=simple
Restart=always
RestartSec=10
ExecStartPre=-/usr/bin/docker stop datadog-synthetics-worker
ExecStartPre=-/usr/bin/docker rm datadog-synthetics-worker
ExecStart=/usr/bin/docker run --name datadog-synthetics-worker \
  --rm \
  -v /var/run/docker.sock:/var/run/docker.sock:ro \
  -v /opt/datadog-synthetic/worker-config.json:/etc/datadog/synthetics-check-runner.json:ro \
  -e DATADOG_API_KEY=${var.datadog_api_key} \
  -e DATADOG_SITE=${var.datadog_site} \
  datadog/synthetics-private-location-worker:latest
ExecStop=/usr/bin/docker stop datadog-synthetics-worker

[Install]
WantedBy=multi-user.target
SERVICEEOF

# Enable and start the synthetic worker service
systemctl daemon-reload
systemctl enable datadog-synthetic-worker
systemctl start datadog-synthetic-worker

echo "Datadog Synthetic Worker installed and started"
echo "Worker Location: Hospital Clinic"
echo "Configuration file: /opt/datadog-synthetic/worker-config.json"

# Create test script for connectivity
cat > /home/ec2-user/test_connectivity.sh <<'SCRIPT'
#!/bin/bash
echo "=== Testing Connectivity from Hospital Clinic ==="
echo ""
echo "Web Server: ${aws_instance.web_server.private_ip}"
echo "App Server: ${aws_instance.app_server.private_ip}"
echo "DB Server:  ${aws_instance.db_server.private_ip}"
echo ""
echo "Testing ICMP (ping)..."
ping -c 3 ${aws_instance.web_server.private_ip}
echo ""
echo "Testing HTTP..."
curl -s http://${aws_instance.web_server.private_ip} | head -10
echo ""
echo "Testing App Server..."
curl -s http://${aws_instance.app_server.private_ip}:8000 | head -10
SCRIPT

chmod +x /home/ec2-user/test_connectivity.sh
chown ec2-user:ec2-user /home/ec2-user/test_connectivity.sh

echo "Hospital Clinic test client setup complete!" > /var/log/user-data-complete
EOF

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 30
    delete_on_termination = true
    encrypted             = true
  }

  tags = {
    Name        = "hospital-clinic-client"
    Location    = "Clinic"
    Role        = "Test Client"
    Environment = var.environment
  }
}

