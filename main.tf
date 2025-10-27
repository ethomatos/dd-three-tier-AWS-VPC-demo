terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.0"
    }
    datadog = {
      source  = "DataDog/datadog"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "ServerMonitoring"
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

provider "datadog" {
  api_key = var.datadog_api_key
  app_key = var.datadog_app_key
}

# Auto-detect current public IPv4 address
data "http" "my_ip" {
  url = "https://api.ipify.org"
}

locals {
  # Use provided IP or auto-detect
  my_ip_cidr = var.my_ip != "" ? var.my_ip : "${chomp(data.http.my_ip.response_body)}/32"
}

# Generate SSH key pair for bastion-to-internal-servers access
resource "tls_private_key" "bastion_internal" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Import the generated public key to AWS
resource "aws_key_pair" "bastion_internal" {
  key_name   = "bastion-internal-key"
  public_key = tls_private_key.bastion_internal.public_key_openssh

  tags = {
    Name    = "bastion-internal-key"
    Purpose = "Bastion to internal servers access"
  }
}

# Create VPC
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "server-monitoring-vpc"
  }
}

# Create Internet Gateway
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "server-monitoring-igw"
  }
}

# Get available AZs
data "aws_availability_zones" "available" {
  state = "available"
}

# Create public subnets
resource "aws_subnet" "public" {
  count = min(3, length(data.aws_availability_zones.available.names))

  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name = "server-monitoring-public-subnet-${count.index + 1}"
  }
}

# Create route table
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  # Routes to Hospital VPCs through Transit Gateway
  route {
    cidr_block         = "10.201.0.0/16"
    transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  }

  route {
    cidr_block         = "10.202.0.0/16"
    transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  }

  tags = {
    Name = "server-monitoring-public-rt"
  }
}

# Associate route table with subnets
resource "aws_route_table_association" "public" {
  count = length(aws_subnet.public)

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# ====================================================================================
# PRIVATE SUBNETS - Application Tier
# ====================================================================================

# Create private subnets for application servers
resource "aws_subnet" "private_app" {
  count = min(3, length(data.aws_availability_zones.available.names))

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index + 10) # 10.0.10.0/24, 10.0.11.0/24, 10.0.12.0/24
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = {
    Name = "private-app-subnet-${count.index + 1}"
    Tier = "Application"
  }
}

# ====================================================================================
# PRIVATE SUBNETS - Database Tier
# ====================================================================================

# Create private subnets for database servers
resource "aws_subnet" "private_db" {
  count = min(3, length(data.aws_availability_zones.available.names))

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index + 20) # 10.0.20.0/24, 10.0.21.0/24, 10.0.22.0/24
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = {
    Name = "private-db-subnet-${count.index + 1}"
    Tier = "Database"
  }
}

# ====================================================================================
# NAT GATEWAY - For Private Subnet Internet Access
# ====================================================================================

# Elastic IP for NAT Gateway
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "nat-gateway-eip"
  }

  depends_on = [aws_internet_gateway.main]
}

# NAT Gateway in first public subnet
resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id

  tags = {
    Name = "main-nat-gateway"
  }

  depends_on = [aws_internet_gateway.main]
}

# Route table for private subnets
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main.id
  }

  # Routes to Hospital VPCs through Transit Gateway
  route {
    cidr_block         = "10.201.0.0/16"
    transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  }

  route {
    cidr_block         = "10.202.0.0/16"
    transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  }

  tags = {
    Name = "private-route-table"
  }
}

# Associate private app subnets with private route table
resource "aws_route_table_association" "private_app" {
  count = length(aws_subnet.private_app)

  subnet_id      = aws_subnet.private_app[count.index].id
  route_table_id = aws_route_table.private.id
}

# Associate private db subnets with private route table
resource "aws_route_table_association" "private_db" {
  count = length(aws_subnet.private_db)

  subnet_id      = aws_subnet.private_db[count.index].id
  route_table_id = aws_route_table.private.id
}

# ====================================================================================
# TRANSIT GATEWAY - Multi-Site Connectivity Hub
# ====================================================================================

# Transit Gateway for hospital site connections
resource "aws_ec2_transit_gateway" "hospital" {
  description                     = "Hospital Cloud Migration Transit Gateway"
  default_route_table_association = "enable"
  default_route_table_propagation = "enable"
  dns_support                     = "enable"
  vpn_ecmp_support                = "enable"

  tags = {
    Name = "hospital-transit-gateway"
  }
}

# Attach VPC to Transit Gateway
resource "aws_ec2_transit_gateway_vpc_attachment" "main" {
  subnet_ids         = aws_subnet.public[*].id
  transit_gateway_id = aws_ec2_transit_gateway.hospital.id
  vpc_id             = aws_vpc.main.id

  tags = {
    Name = "main-vpc-tgw-attachment"
  }
}

# ====================================================================================
# TRANSIT GATEWAY - Multi-VPC Connectivity
# ====================================================================================
# Transit Gateway configuration moved below (after VPC attachment resources)

# Get the latest Amazon Linux 2023 AMI
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
  
  # Pin to specific AMI to prevent automatic instance replacement
  # Current AMI: ami-02c8959de9191ff8c (locked on Oct 24, 2025)
  filter {
    name   = "image-id"
    values = ["ami-02c8959de9191ff8c"]
  }
}

# Alias for hospital_vpcs.tf compatibility
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
  
  # Pin to specific AMI to prevent automatic instance replacement
  # Current AMI: ami-02c8959de9191ff8c (locked on Oct 24, 2025)
  filter {
    name   = "image-id"
    values = ["ami-02c8959de9191ff8c"]
  }
}

# ====================================================================================
# SECURITY GROUPS - 3-Tier Architecture
# ====================================================================================

# Security Group for Application Load Balancer
resource "aws_security_group" "alb" {
  name        = "hospital-alb-sg"
  description = "Security group for internal ALB - accessible from hospital VPN only"
  vpc_id      = aws_vpc.main.id

  # HTTP from Hospital VPCs
  ingress {
    description = "HTTP from Hospital VPCs"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"] # Hospital Campus and Clinic VPCs
  }

  # HTTPS from Hospital VPCs
  ingress {
    description = "HTTPS from Hospital VPCs"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"] # Hospital Campus and Clinic VPCs
  }

  # Outbound to web servers
  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "hospital-alb-sg"
  }
}

# Security Group for Web Tier (server-1: Nginx)
resource "aws_security_group" "web" {
  name        = "hospital-web-sg"
  description = "Security group for web servers (Nginx)"
  vpc_id      = aws_vpc.main.id

  # HTTP from Main VPC (includes ALB, bastion, internal access)
  ingress {
    description = "HTTP from Main VPC"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }

  # HTTPS from Main VPC (includes ALB, bastion, internal access)
  ingress {
    description = "HTTPS from Main VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }

  # HTTP from Hospital VPCs (Campus + Clinic)
  ingress {
    description = "HTTP from Hospital VPCs"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"]
  }

  # HTTP from My Public IP for laptop access
  ingress {
    description = "HTTP from my laptop"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["${data.http.my_ip.response_body}/32"]
  }

  # HTTPS from Hospital VPCs (Campus + Clinic)
  ingress {
    description = "HTTPS from Hospital VPCs"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"]
  }

  # ICMP (ping) from all VPCs for testing and Datadog Network Path
  ingress {
    description = "ICMP from all VPCs"
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = ["10.0.0.0/16", "10.201.0.0/16", "10.202.0.0/16"]
  }

  # UDP traceroute from Hospital VPCs for Datadog Network Path
  ingress {
    description = "Traceroute from Hospital VPCs"
    from_port   = 33434
    to_port     = 33534
    protocol    = "udp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"]
  }

  # SSH from bastion (all public subnets)
  ingress {
    description = "SSH from bastion"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] # All public subnets
  }

  # Outbound traffic
  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "hospital-web-sg"
  }
}

# Security Group for App Tier (server-2: Python/Flask)
resource "aws_security_group" "app" {
  name        = "hospital-app-sg"
  description = "Security group for application servers (Python/Flask)"
  vpc_id      = aws_vpc.main.id

  # Application port from web tier
  ingress {
    description     = "App port from web tier"
    from_port       = 8000
    to_port         = 8000
    protocol        = "tcp"
    security_groups = [aws_security_group.web.id]
  }

  # ICMP from Hospital VPCs for Datadog Network Path
  ingress {
    description = "ICMP from Hospital VPCs"
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"]
  }

  # UDP traceroute from Hospital VPCs for Datadog Network Path
  ingress {
    description = "Traceroute from Hospital VPCs"
    from_port   = 33434
    to_port     = 33534
    protocol    = "udp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"]
  }

  # SSH from bastion (all public subnets)
  ingress {
    description = "SSH from bastion"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] # All public subnets
  }

  # Outbound traffic
  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "hospital-app-sg"
  }
}

# Security Group for Database Tier (server-3: MySQL)
resource "aws_security_group" "db" {
  name        = "hospital-db-sg"
  description = "Security group for database servers (MySQL)"
  vpc_id      = aws_vpc.main.id

  # MySQL from app tier
  ingress {
    description     = "MySQL from app tier"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
  }

  # ICMP from Hospital VPCs for Datadog Network Path
  ingress {
    description = "ICMP from Hospital VPCs"
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"]
  }

  # UDP traceroute from Hospital VPCs for Datadog Network Path
  ingress {
    description = "Traceroute from Hospital VPCs"
    from_port   = 33434
    to_port     = 33534
    protocol    = "udp"
    cidr_blocks = ["10.201.0.0/16", "10.202.0.0/16"]
  }

  # SSH from bastion (all public subnets)
  ingress {
    description = "SSH from bastion"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] # All public subnets
  }

  # Outbound traffic
  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "hospital-db-sg"
  }
}

# Security Group for Bastion Host (server-4)
resource "aws_security_group" "bastion" {
  name        = "hospital-bastion-sg"
  description = "Security group for bastion/jump host"
  vpc_id      = aws_vpc.main.id

  # SSH from your home IP
  ingress {
    description      = "SSH from home network"
    from_port        = 22
    to_port          = 22
    protocol         = "tcp"
    cidr_blocks      = [local.my_ip_cidr]
    ipv6_cidr_blocks = ["2600:4041:53a4:5b00:5d49:f89d:70dd:a516/128"]
  }

  # Outbound traffic
  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "hospital-bastion-sg"
  }
}

# ====================================================================================
# APPLICATION LOAD BALANCER - Internal (VPN Access Only)
# ====================================================================================

# Internal Application Load Balancer
resource "aws_lb" "hospital" {
  name               = "hospital-internal-alb"
  internal           = true
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  enable_deletion_protection = false

  tags = {
    Name = "hospital-internal-alb"
  }
}

# Target Group for Web Servers
resource "aws_lb_target_group" "web" {
  name     = "hospital-web-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 2
    timeout             = 5
    interval            = 30
    path                = "/"
    protocol            = "HTTP"
  }

  tags = {
    Name = "hospital-web-target-group"
  }
}

# ALB Listener - HTTP
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.hospital.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
}

# Note: Target group attachment is created separately after instances are defined

# ====================================================================================
# EC2 INSTANCES - 3-Tier Architecture + Bastion
# ====================================================================================

# Locals for common user data functions
locals {
  # Common setup WITH Single Step APM (for web, db, bastion, hospital clients)
  # NOTE: Service and version tags are added per-instance for unified service tagging
  common_setup = <<-COMMON
    # Detect the Linux distribution
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$ID
        VERSION=$VERSION_ID
        echo "Detected OS: $NAME $VERSION"
    else
        echo "Cannot detect OS, assuming Amazon Linux"
        OS="amzn"
    fi
    
    # Determine the appropriate package manager and update command
    if [ "$OS" = "amzn" ] || [ "$OS" = "rhel" ] || [ "$OS" = "centos" ] || [ "$OS" = "fedora" ]; then
        PKG_MANAGER="yum"
        UPDATE_CMD="yum update -y"
        INSTALL_CMD="yum install -y"
        
        if command -v dnf &> /dev/null; then
            PKG_MANAGER="dnf"
            UPDATE_CMD="dnf update -y"
            INSTALL_CMD="dnf install -y"
        fi
    elif [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
        PKG_MANAGER="apt"
        UPDATE_CMD="apt-get update && apt-get upgrade -y"
        INSTALL_CMD="apt-get install -y"
    else
        PKG_MANAGER="yum"
        UPDATE_CMD="yum update -y"
        INSTALL_CMD="yum install -y"
    fi
    
    # Run system updates
    echo "=== Running System Updates ==="
    $UPDATE_CMD
    
    # Install Datadog Agent with Single Step APM enabled
    # NOTE: DD_TAGS will be set per-instance to include service-specific tags
    echo "=== Installing Datadog Agent with Single Step APM ==="
    DD_API_KEY="${var.datadog_api_key}" \
    DD_SITE="${var.datadog_site}" \
    DD_APM_INSTRUMENTATION_ENABLED=host \
    DD_REMOTE_UPDATES=true \
    DD_ENV="${var.datadog_env}" \
    DD_APM_INSTRUMENTATION_LIBRARIES=java:1,python:3 \
    DD_TAGS="env:${var.datadog_env},availability:true,performance:true,ddmonitor:true" \
    bash -c "$(curl -L https://install.datadoghq.com/scripts/install_script_agent7.sh)"
    
    # Add dd-agent to systemd-journal group for log access
    echo "=== Configuring Datadog Agent Permissions ==="
    usermod -a -G systemd-journal dd-agent
    
    echo "=== Datadog Agent Installation Complete ==="
  COMMON

  # Common setup WITHOUT Single Step APM (for app server with manual instrumentation)
  # NOTE: Service and version tags are added per-instance for unified service tagging
  common_setup_no_apm = <<-COMMON
    # Detect the Linux distribution
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$ID
        VERSION=$VERSION_ID
        echo "Detected OS: $NAME $VERSION"
    else
        echo "Cannot detect OS, assuming Amazon Linux"
        OS="amzn"
    fi
    
    # Determine the appropriate package manager and update command
    if [ "$OS" = "amzn" ] || [ "$OS" = "rhel" ] || [ "$OS" = "centos" ] || [ "$OS" = "fedora" ]; then
        PKG_MANAGER="yum"
        UPDATE_CMD="yum update -y"
        INSTALL_CMD="yum install -y"
        
        if command -v dnf &> /dev/null; then
            PKG_MANAGER="dnf"
            UPDATE_CMD="dnf update -y"
            INSTALL_CMD="dnf install -y"
        fi
    elif [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
        PKG_MANAGER="apt"
        UPDATE_CMD="apt-get update && apt-get upgrade -y"
        INSTALL_CMD="apt-get install -y"
    else
        PKG_MANAGER="yum"
        UPDATE_CMD="yum update -y"
        INSTALL_CMD="yum install -y"
    fi
    
    # Run system updates
    echo "=== Running System Updates ==="
    $UPDATE_CMD
    
    # Install Datadog Agent WITHOUT Single Step APM
    # (Manual ddtrace instrumentation in application code instead)
    # NOTE: DD_TAGS will be set per-instance to include service-specific tags
    echo "=== Installing Datadog Agent (No Single Step APM) ==="
    echo "NOTE: Single Step APM disabled for this instance"
    echo "Using manual ddtrace instrumentation for DBM-APM correlation"
    DD_API_KEY="${var.datadog_api_key}" \
    DD_SITE="${var.datadog_site}" \
    DD_REMOTE_UPDATES=true \
    DD_ENV="${var.datadog_env}" \
    DD_TAGS="env:${var.datadog_env},availability:true,performance:true,ddmonitor:true" \
    bash -c "$(curl -L https://install.datadoghq.com/scripts/install_script_agent7.sh)"
    
    # Add dd-agent to systemd-journal group for log access
    echo "=== Configuring Datadog Agent Permissions ==="
    usermod -a -G systemd-journal dd-agent
    
    echo "=== Datadog Agent Installation Complete ==="
  COMMON
}

# SERVER-1: Web Server (Nginx) - Public Subnet
resource "aws_instance" "web_server" {
  ami           = data.aws_ami.amazon_linux_2023.id
  instance_type = var.instance_type
  key_name      = aws_key_pair.bastion_internal.key_name # Uses bastion's key

  vpc_security_group_ids = [aws_security_group.web.id]
  subnet_id              = aws_subnet.public[0].id

  monitoring                  = false
  user_data_replace_on_change = true

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true
  }

  user_data = <<-EOF
#!/bin/bash
exec > >(tee /var/log/user-data.log)
exec 2>&1

echo "=== SERVER-1: Web Server (Nginx) Setup ==="
echo "Timestamp: $(date)"

${local.common_setup}

# Add unified service tagging (service + location)
# Modify the inline tags list to add service and location tags
echo "=== Adding Unified Service Tags ==="
sed -i "s/tags: \[/tags: ['service:hospital-web', 'location:portal', /" /etc/datadog-agent/datadog.yaml
systemctl restart datadog-agent

# Install Nginx
echo "=== Installing Nginx ==="
$INSTALL_CMD nginx

# Get private IPs
APP_SERVER_IP="${aws_instance.app_server.private_ip}"

# Configure Nginx to serve static HTML and proxy API calls
cat > /etc/nginx/nginx.conf << 'NGINX_CONF'
user nginx;
worker_processes auto;
error_log /var/log/nginx/error.log;
pid /run/nginx.pid;

events {
    worker_connections 1024;
}

http {
    log_format  main  '$remote_addr - $remote_user [$time_local] "$request" '
                      '$status $body_bytes_sent "$http_referer" '
                      '"$http_user_agent" "$http_x_forwarded_for"';

    access_log  /var/log/nginx/access.log  main;

    sendfile            on;
    tcp_nopush          on;
    tcp_nodelay         on;
    keepalive_timeout   65;
    types_hash_max_size 2048;

    include             /etc/nginx/mime.types;
    default_type        application/octet-stream;

    upstream app_servers {
        server APP_SERVER_IP:8000;
    }

    server {
        listen       80;
        server_name  _;
        
        # Serve static files from this directory
        root /usr/share/nginx/html;
        index index.html;

        # Serve index.html for root path
        location = / {
            try_files /index.html =404;
            add_header Cache-Control "no-cache, no-store, must-revalidate";
        }

        # API endpoints proxy to Flask
        location ~ ^/(health|patients|stats) {
            proxy_pass http://app_servers;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
        }

        # Nginx-level health check
        location /nginx-health {
            return 200 "OK\n";
            add_header Content-Type text/plain;
        }
    }
}
NGINX_CONF

# Replace APP_SERVER_IP with actual IP
sed -i "s/APP_SERVER_IP/$APP_SERVER_IP/" /etc/nginx/nginx.conf

# Create Web UI - Minimal Patient Portal with Datadog RUM
echo "=== Creating Patient Portal Web UI ==="
cat > /usr/share/nginx/html/index.html << 'HTML_EOF'
<!DOCTYPE html>
<html><head><meta charset="UTF-8"><title>Hospital Patient Portal</title>
<script src="https://www.datadoghq-browser-agent.com/us1/v5/datadog-rum.js"></script>
<script>window.DD_RUM&&window.DD_RUM.init({applicationId:'12d75bc4-ea29-4dd8-8828-0d62d55ba1f2',clientToken:'pub70397c09cc4ba8c264e73ccca88a783e',site:'datadoghq.com',service:'patient-portal',env:'hss',version:'1.0.0',sessionSampleRate:100,sessionReplaySampleRate:20,trackUserInteractions:true});</script>
<style>*{margin:0;padding:0;box-sizing:border-box}body{font-family:Arial,sans-serif;background:#667eea;color:#333;padding:20px}.container{max-width:800px;margin:0 auto;background:#fff;border-radius:8px;padding:20px}h1{color:#667eea;margin-bottom:10px}select,button{width:100%;padding:10px;margin:10px 0;border-radius:4px;border:1px solid #ddd}button{background:#667eea;color:#fff;cursor:pointer;border:none}button:hover{background:#5568d3}#result{margin-top:20px;display:none}table{width:100%;border-collapse:collapse;margin-top:10px}th,td{padding:8px;border:1px solid #ddd;text-align:left}th{background:#667eea;color:#fff}.loading{text-align:center;padding:20px}</style>
</head><body><div class="container"><h1>🏥 Hospital Patient Portal</h1><p>3-Tier Demo</p>
<select id="patientSelect"><option value="">Loading...</option></select>
<button onclick="viewPatient()">View Patient</button>
<button onclick="viewAll()">View All Patients</button>
<div id="result"></div></div>
<script>let patients=[];
async function load(){try{const r=await fetch('/patients');const d=await r.json();if(d.success){patients=d.patients;const s=document.getElementById('patientSelect');s.innerHTML='<option value="">Select Patient</option>'+patients.map(p=>`<option value="$${p.id}">$${p.first_name} $${p.last_name}</option>`).join('');}}catch(e){console.error(e);}}
async function viewPatient(){const id=document.getElementById('patientSelect').value;if(!id)return alert('Select a patient');const res=document.getElementById('result');res.style.display='block';res.innerHTML='<div class="loading">Loading...</div>';try{const r=await fetch('/patients/'+id);const d=await r.json();if(d.success){const p=d.patient;res.innerHTML=`<h2>$${p.first_name} $${p.last_name}</h2><p>ID: $${p.id}</p><p>DOB: $${p.date_of_birth}</p><p>Email: $${p.email}</p><p>Phone: $${p.phone}</p>`;}}catch(e){res.innerHTML='<p>Error loading patient</p>';}}
async function viewAll(){const res=document.getElementById('result');res.style.display='block';res.innerHTML='<div class="loading">Loading...</div>';try{const r=await fetch('/patients');const d=await r.json();if(d.success){res.innerHTML=`<h2>All Patients ($${d.count})</h2><table><thead><tr><th>ID</th><th>Name</th><th>DOB</th><th>Email</th></tr></thead><tbody>`+d.patients.map(p=>`<tr><td>$${p.id}</td><td>$${p.first_name} $${p.last_name}</td><td>$${p.date_of_birth}</td><td>$${p.email}</td></tr>`).join('')+'</tbody></table>';}}catch(e){res.innerHTML='<p>Error loading patients</p>';}}
document.addEventListener('DOMContentLoaded',load);
</script></body></html>
HTML_EOF

# Set proper permissions
chmod 644 /usr/share/nginx/html/index.html
chown nginx:nginx /usr/share/nginx/html/index.html

echo "Web UI created successfully"

# Start and enable Nginx
systemctl start nginx
systemctl enable nginx

echo "=== Setup Complete ==="
echo "Timestamp: $(date)"
EOF

  tags = {
    Name        = "server-1-web"
    Tier        = "Web"
    Environment = var.datadog_env
    Service     = "nginx"
    Role        = "web-server"
  }
}

# SERVER-2: Application Server (Python/Flask) - Private Subnet
resource "aws_instance" "app_server" {
  ami           = data.aws_ami.amazon_linux_2023.id
  instance_type = var.instance_type
  key_name      = aws_key_pair.bastion_internal.key_name # Uses bastion's key

  vpc_security_group_ids = [aws_security_group.app.id]
  subnet_id              = aws_subnet.private_app[0].id

  monitoring                  = false
  user_data_replace_on_change = true

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true
  }

  user_data = <<-EOF
#!/bin/bash
exec > >(tee /var/log/user-data.log)
exec 2>&1

echo "=== SERVER-2: Application Server (Python/Flask) Setup ==="
echo "Timestamp: $(date)"

${local.common_setup_no_apm}

# Auto-increment version tag to simulate releases
# Version increments: 1.0 -> 1.1 -> ... -> 1.9 -> 2.0 -> 2.1 -> etc.
echo "=== Version Management ==="
VERSION_FILE="/var/lib/hospital-app/version"
mkdir -p /var/lib/hospital-app

if [ -f "$VERSION_FILE" ]; then
  # Read current version
  CURRENT_VERSION=$(cat "$VERSION_FILE")
  echo "Current version: $CURRENT_VERSION"
  
  # Parse major and minor version
  MAJOR=$(echo "$CURRENT_VERSION" | cut -d. -f1)
  MINOR=$(echo "$CURRENT_VERSION" | cut -d. -f2)
  
  # Increment version
  if [ "$MINOR" -lt 9 ]; then
    # Increment minor version (1.0 -> 1.1)
    MINOR=$((MINOR + 1))
  else
    # Increment major version and reset minor (1.9 -> 2.0)
    MAJOR=$((MAJOR + 1))
    MINOR=0
  fi
  
  APP_VERSION="$MAJOR.$MINOR"
  echo "New version: $APP_VERSION"
else
  # First deployment
  APP_VERSION="1.0"
  echo "Initial deployment - version: $APP_VERSION"
fi

# Save new version to file
echo "$APP_VERSION" > "$VERSION_FILE"
chmod 644 "$VERSION_FILE"

echo "=== Release Version: $APP_VERSION ==="

# Add unified service tagging (service + version + location)
# Modify the inline tags list to add service, version, and location tags
echo "=== Adding Unified Service Tags ==="
sed -i "s/tags: \[/tags: ['service:hospital-app', 'version:$APP_VERSION', 'location:portal', /" /etc/datadog-agent/datadog.yaml
systemctl restart datadog-agent

# Install Python and dependencies
echo "=== Installing Python and Flask ==="
$INSTALL_CMD python3 python3-pip

# Get database IP
DB_SERVER_IP="${aws_instance.db_server.private_ip}"

# Create Flask application directory
mkdir -p /opt/hospital_app
cd /opt/hospital_app

# Install Flask, MySQL connector, and Datadog APM tracer
pip3 install flask mysql-connector-python "ddtrace>=1.9.0"

# Create Flask application with APM and DBM correlation
cat > /opt/hospital_app/app.py << 'FLASK_APP'
# IMPORTANT: ddtrace must be imported and initialized FIRST, before any other imports
# This enables automatic instrumentation of Flask and MySQL
from ddtrace import tracer, patch_all

# Patch all supported libraries for automatic instrumentation
# This includes Flask, mysql-connector-python, and more
# Service name, environment, and version are set via DD_SERVICE, DD_ENV, DD_VERSION env vars
# DBM propagation is enabled via DD_DBM_PROPAGATION_MODE=full env var
patch_all()

from flask import Flask, jsonify, request
import mysql.connector
import os
from datetime import datetime

app = Flask(__name__)

# Database configuration
DB_CONFIG = {
    'host': 'DB_SERVER_IP',
    'user': 'hospital_app',
    'password': 'Hospital2024!',
    'database': 'hospital_db'
}

@app.route('/')
def home():
    # Try to connect to database and get stats
    db_info = {'status': 'disconnected', 'patient_count': 0, 'error': None}
    try:
        conn = mysql.connector.connect(**DB_CONFIG, connection_timeout=3)
        cursor = conn.cursor()
        cursor.execute("SELECT COUNT(*) as count FROM patients")
        result = cursor.fetchone()
        db_info['status'] = 'connected'
        db_info['patient_count'] = result[0]
        cursor.close()
        conn.close()
    except Exception as e:
        db_info['error'] = str(e)
    
    return jsonify({
        'service': 'Hospital Cloud Application',
        'tier_architecture': '3-Tier (Web → App → Database)',
        'status': 'running',
        'version': '1.0',
        'web_server': 'Nginx (Reverse Proxy)',
        'app_server': 'Python Flask',
        'database': {
            'type': 'MySQL (MariaDB)',
            'connection_status': db_info['status'],
            'patient_records': db_info['patient_count'],
            'error': db_info['error']
        },
        'demo_endpoints': {
            '/': 'This page - shows 3-tier connectivity',
            '/health': 'Health check with database ping',
            '/patients': 'List all patients from database',
            '/patients/<id>': 'Get specific patient by ID',
            '/stats': 'Database statistics'
        },
        'timestamp': datetime.now().isoformat(),
        'message': 'Database successfully contacted!' if db_info['status'] == 'connected' else 'Database connection failed'
    })

@app.route('/health')
def health():
    db_details = {'status': 'disconnected', 'latency_ms': None, 'error': None}
    try:
        start_time = datetime.now()
        conn = mysql.connector.connect(**DB_CONFIG, connection_timeout=3)
        cursor = conn.cursor()
        cursor.execute("SELECT 1")
        cursor.fetchone()
        end_time = datetime.now()
        latency = (end_time - start_time).total_seconds() * 1000
        cursor.close()
        conn.close()
        db_details['status'] = 'connected'
        db_details['latency_ms'] = round(latency, 2)
    except Exception as e:
        db_details['error'] = str(e)
    
    return jsonify({
        'status': 'healthy',
        'tier_flow': 'Client → Nginx (Web) → Flask (App) → MySQL (Database)',
        'database': db_details,
        'timestamp': datetime.now().isoformat()
    })

@app.route('/patients', methods=['GET'])
def get_patients():
    try:
        conn = mysql.connector.connect(**DB_CONFIG)
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id, first_name, last_name, date_of_birth, email, phone FROM patients ORDER BY id")
        patients = cursor.fetchall()
        cursor.close()
        conn.close()
        return jsonify({
            'success': True,
            'message': 'Successfully retrieved patient records from database',
            'count': len(patients),
            'database_contacted': True,
            'patients': patients,
            'tier_flow': 'Request → Nginx → Flask → MySQL → Response',
            'timestamp': datetime.now().isoformat()
        })
    except Exception as e:
        return jsonify({
            'success': False,
            'error': str(e),
            'database_contacted': False
        }), 500

@app.route('/patients/<int:patient_id>', methods=['GET'])
def get_patient(patient_id):
    try:
        conn = mysql.connector.connect(**DB_CONFIG)
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT * FROM patients WHERE id = %s", (patient_id,))
        patient = cursor.fetchone()
        cursor.close()
        conn.close()
        
        if patient:
            return jsonify({
                'success': True,
                'database_contacted': True,
                'patient': patient,
                'message': f'Patient record for ID {patient_id} retrieved successfully from database'
            })
        else:
            return jsonify({
                'success': False,
                'database_contacted': True,
                'message': f'Patient with ID {patient_id} not found'
            }), 404
    except Exception as e:
        return jsonify({
            'success': False,
            'error': str(e),
            'database_contacted': False
        }), 500

@app.route('/stats', methods=['GET'])
def get_stats():
    try:
        conn = mysql.connector.connect(**DB_CONFIG)
        cursor = conn.cursor(dictionary=True)
        
        # Get total patients
        cursor.execute("SELECT COUNT(*) as total FROM patients")
        total = cursor.fetchone()['total']
        
        # Get database size
        cursor.execute("SELECT table_name, round(((data_length + index_length) / 1024), 2) AS size_kb FROM information_schema.TABLES WHERE table_schema = 'hospital_db'")
        tables = cursor.fetchall()
        
        cursor.close()
        conn.close()
        
        return jsonify({
            'success': True,
            'database_contacted': True,
            'statistics': {
                'total_patients': total,
                'database_name': 'hospital_db',
                'tables': tables
            },
            'message': 'Database statistics retrieved successfully',
            'timestamp': datetime.now().isoformat()
        })
    except Exception as e:
        return jsonify({
            'success': False,
            'error': str(e),
            'database_contacted': False
        }), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=8000)
FLASK_APP

# Replace placeholders with actual values
sed -i "s/DB_SERVER_IP/$DB_SERVER_IP/" /opt/hospital_app/app.py
sed -i "s/ENV_TAG/${var.datadog_env}/" /opt/hospital_app/app.py

# Create systemd service with Datadog APM environment variables
cat > /etc/systemd/system/hospital_app.service << 'SERVICE'
[Unit]
Description=Hospital Flask Application with Datadog APM
After=network.target

[Service]
Type=simple
User=root
WorkingDirectory=/opt/hospital_app

# Datadog APM Configuration
Environment="DD_SERVICE=hospital-app"
Environment="DD_ENV=${var.datadog_env}"
Environment="DD_VERSION=APP_VERSION_PLACEHOLDER"
Environment="DD_TRACE_AGENT_URL=unix:///var/run/datadog/apm.socket"

# Enable DBM propagation for APM-DBM correlation
# This adds trace context to SQL queries as comments
Environment="DD_DBM_PROPAGATION_MODE=full"

# Enable trace analytics
Environment="DD_TRACE_ANALYTICS_ENABLED=true"

# APM sampling (100% for demo, adjust for production)
Environment="DD_TRACE_SAMPLE_RATE=1.0"

ExecStart=/usr/bin/python3 /opt/hospital_app/app.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
SERVICE

# Replace version placeholder with actual version
sed -i "s/APP_VERSION_PLACEHOLDER/$APP_VERSION/" /etc/systemd/system/hospital_app.service

# Start and enable the service
systemctl daemon-reload
systemctl start hospital_app
systemctl enable hospital_app

echo "=== Setup Complete ==="
echo "=== Deployed hospital-app version: $APP_VERSION ==="
echo "$APP_VERSION" > /var/log/hospital-app-version.log
echo "Timestamp: $(date)"
EOF

  tags = {
    Name        = "server-2-app"
    Tier        = "Application"
    Environment = var.datadog_env
    Service     = "flask"
    Role        = "app-server"
  }
}

# SERVER-3: Database Server (MySQL) - Private Subnet
resource "aws_instance" "db_server" {
  ami           = data.aws_ami.amazon_linux_2023.id
  instance_type = "t3.medium" # Upgraded from t3.micro for better performance
  key_name      = aws_key_pair.bastion_internal.key_name # Uses bastion's key

  vpc_security_group_ids = [aws_security_group.db.id]
  subnet_id              = aws_subnet.private_db[0].id

  monitoring                  = false
  user_data_replace_on_change = true

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true
  }

  user_data = <<-EOF
#!/bin/bash
exec > >(tee /var/log/user-data.log)
exec 2>&1

echo "=== SERVER-3: Database Server (MySQL) Setup ==="
echo "Timestamp: $(date)"

${local.common_setup}

# Add unified service tagging (service + location)
# Modify the inline tags list to add service and location tags
echo "=== Adding Unified Service Tags ==="
sed -i "s/tags: \[/tags: ['service:hospital-db', 'location:portal', /" /etc/datadog-agent/datadog.yaml
systemctl restart datadog-agent

# Install MySQL
echo "=== Installing MySQL ==="
$INSTALL_CMD mariadb105-server

# Configure MySQL for Datadog Database Monitoring
echo "=== Configuring MySQL for Datadog DBM ==="

# Create MySQL configuration file to enable performance_schema
cat > /etc/my.cnf.d/datadog.cnf << 'MYSQL_CONFIG'
[mysqld]
# Enable performance_schema for Datadog Database Monitoring
performance_schema = ON
max_digest_length = 4096
performance_schema_max_digest_length = 4096
performance_schema_max_sql_text_length = 4096

# Event collection configuration
performance-schema-consumer-events-statements-current = ON
performance-schema-consumer-events-waits-current = ON
performance-schema-consumer-events-statements-history-long = ON
performance-schema-consumer-events-statements-history = ON

# Allow remote connections
bind-address = 0.0.0.0

# Enable MySQL logs for Datadog
general_log = ON
general_log_file = /var/log/mysql/general.log
slow_query_log = ON
slow_query_log_file = /var/log/mysql/slow-query.log
long_query_time = 2

# Error log
log_error = /var/log/mysql/error.log
MYSQL_CONFIG

# Create MySQL log directory
mkdir -p /var/log/mysql
chown mysql:mysql /var/log/mysql
chmod 755 /var/log/mysql

# Start and enable MySQL
systemctl start mariadb
systemctl enable mariadb

# Wait for MySQL to be ready
echo "Waiting for MySQL to be ready..."
sleep 10

# Secure MySQL installation and create database
mysql -u root << 'MYSQL_SETUP'
-- Set root password
ALTER USER 'root'@'localhost' IDENTIFIED BY 'RootPass2024!';

-- Create database
CREATE DATABASE IF NOT EXISTS hospital_db;

-- Create application user
CREATE USER IF NOT EXISTS 'hospital_app'@'%' IDENTIFIED BY 'Hospital2024!';
GRANT ALL PRIVILEGES ON hospital_db.* TO 'hospital_app'@'%';

-- Create Datadog monitoring user (following official Datadog DBM setup guide)
CREATE USER IF NOT EXISTS 'datadog'@'%' IDENTIFIED BY 'DatadogDBM2024!';

-- Grant replication permissions (for DBM)
GRANT REPLICATION CLIENT ON *.* TO 'datadog'@'%';

-- Grant MariaDB-specific replication monitoring (for MariaDB 10.5+)
-- This prevents "Access denied; you need SLAVE MONITOR privilege" warnings
GRANT SLAVE MONITOR ON *.* TO 'datadog'@'%';

-- Grant process permissions (for DBM)
GRANT PROCESS ON *.* TO 'datadog'@'%';

-- Grant SELECT on performance_schema (for DBM metrics)
GRANT SELECT ON performance_schema.* TO 'datadog'@'%';

-- Grant SELECT on mysql database (for DBM)
GRANT SELECT ON mysql.* TO 'datadog'@'%';

-- Grant SELECT on all databases for schema collection
GRANT SELECT ON *.* TO 'datadog'@'%';

FLUSH PRIVILEGES;

-- Use the database
USE hospital_db;

-- Create sample patients table
CREATE TABLE IF NOT EXISTS patients (
    id INT AUTO_INCREMENT PRIMARY KEY,
    first_name VARCHAR(50) NOT NULL,
    last_name VARCHAR(50) NOT NULL,
    date_of_birth DATE,
    email VARCHAR(100),
    phone VARCHAR(20),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Insert initial sample data (5 patients)
INSERT INTO patients (first_name, last_name, date_of_birth, email, phone) VALUES
('John', 'Doe', '1980-05-15', 'john.doe@email.com', '555-0101'),
('Jane', 'Smith', '1975-08-22', 'jane.smith@email.com', '555-0102'),
('Michael', 'Johnson', '1990-12-03', 'michael.j@email.com', '555-0103'),
('Emily', 'Williams', '1985-03-17', 'emily.w@email.com', '555-0104'),
('David', 'Brown', '1978-11-29', 'david.b@email.com', '555-0105');
MYSQL_SETUP

# Generate 995 additional random patients (total: 1000)
echo "=== Generating 1000 Patient Records ==="

# Use a stored procedure approach for MySQL WHILE loop
mysql -u root -pRootPass2024! hospital_db << 'GENERATE_SQL'
DELIMITER //
CREATE PROCEDURE generate_patients()
BEGIN
    DECLARE counter INT DEFAULT 6;
    WHILE counter <= 1000 DO
        INSERT INTO patients (first_name, last_name, date_of_birth, email, phone) VALUES (
            CONCAT('Patient', counter),
            CONCAT('User', counter),
            DATE_ADD('1950-01-01', INTERVAL FLOOR(RAND() * 22000) DAY),
            CONCAT('patient', counter, '@email.com'),
            CONCAT('555-', LPAD(FLOOR(RAND() * 10000), 4, '0'))
        );
        SET counter = counter + 1;
    END WHILE;
    SELECT COUNT(*) as total_patients FROM patients;
END //
DELIMITER ;

-- Execute the procedure
CALL generate_patients();

-- Drop the procedure after use
DROP PROCEDURE generate_patients;
GENERATE_SQL

echo "Patient generation complete"

# Set up runtime consumers for Database Monitoring
mysql -u root -pRootPass2024! << 'CONSUMERS_SETUP'
-- Enable runtime consumers (required for DBM)
UPDATE performance_schema.setup_consumers SET enabled = 'YES' WHERE name LIKE 'events_statements_%';
UPDATE performance_schema.setup_consumers SET enabled = 'YES' WHERE name LIKE 'events_waits_%';
UPDATE performance_schema.setup_consumers SET enabled = 'YES' WHERE name = 'statements_digest';

-- Verify consumers are enabled
SELECT name, enabled FROM performance_schema.setup_consumers WHERE name LIKE 'events_%' OR name = 'statements_digest';
CONSUMERS_SETUP

# Configure Datadog Agent for Database Monitoring
echo "=== Configuring Datadog Agent for MySQL DBM ==="

# Create mysql.d configuration directory
mkdir -p /etc/datadog-agent/conf.d/mysql.d

# Create MySQL integration configuration for DBM
cat > /etc/datadog-agent/conf.d/mysql.d/conf.yaml << 'DD_MYSQL_CONFIG'
init_config:

instances:
  # Database Monitoring configuration
  - dbm: true
    host: localhost
    port: 3306
    username: datadog
    password: DatadogDBM2024!
    
    # Schema collection
    collect_schemas:
      enabled: true
    
    # Custom queries for patient table monitoring
    custom_queries:
      - query: SELECT COUNT(*) as patient_count FROM hospital_db.patients;
        columns:
          - name: mysql.custom.patient_count
            type: gauge
        tags:
          - database:hospital_db
          - table:patients
    
    # Tags for organization (service matches agent-level tag for consistency)
    tags:
      - env:${var.datadog_env}
      - service:hospital-db
      - role:database
      - tier:database
      - database:hospital_db
DD_MYSQL_CONFIG

# Set proper permissions
chown dd-agent:dd-agent /etc/datadog-agent/conf.d/mysql.d/conf.yaml
chmod 640 /etc/datadog-agent/conf.d/mysql.d/conf.yaml

# Enable log collection in datadog.yaml
if grep -q "^logs_enabled:" /etc/datadog-agent/datadog.yaml; then
  sed -i 's/^logs_enabled:.*/logs_enabled: true/' /etc/datadog-agent/datadog.yaml
else
  echo "logs_enabled: true" >> /etc/datadog-agent/datadog.yaml
fi

# Configure MySQL log collection
cat > /etc/datadog-agent/conf.d/mysql.d/logs.yaml << 'DD_MYSQL_LOGS'
logs:
  - type: file
    path: /var/log/mysql/error.log
    source: mysql
    service: mysql
    tags:
      - env:${var.datadog_env}
      - tier:database
      
  - type: file
    path: /var/log/mysql/slow-query.log
    source: mysql
    service: mysql
    tags:
      - env:${var.datadog_env}
      - tier:database
    log_processing_rules:
      - type: multi_line
        name: new_slow_query_log_entry
        pattern: "# Time:"
        
  - type: file
    path: /var/log/mysql/general.log
    source: mysql
    service: mysql
    tags:
      - env:${var.datadog_env}
      - tier:database
DD_MYSQL_LOGS

# Set proper permissions for log file
chown dd-agent:dd-agent /etc/datadog-agent/conf.d/mysql.d/logs.yaml
chmod 640 /etc/datadog-agent/conf.d/mysql.d/logs.yaml

# Add dd-agent to mysql group for log access
usermod -a -G mysql dd-agent

# Set log file permissions
chmod 644 /var/log/mysql/*.log 2>/dev/null || true

# Restart Datadog Agent to apply changes
systemctl restart datadog-agent

echo "=== Database Monitoring Setup Complete ==="
echo "MySQL is configured for Datadog Database Monitoring"
echo "Datadog user: datadog"
echo "Performance schema: ENABLED"
echo "Schema collection: ENABLED"
echo "Log collection: ENABLED"
echo "Timestamp: $(date)"
EOF

  tags = {
    Name        = "server-3-db"
    Tier        = "Database"
    Environment = var.datadog_env
    Service     = "mysql"
    Role        = "db-server"
  }
}

# SERVER-4: Bastion Host - Public Subnet
resource "aws_instance" "bastion" {
  ami           = data.aws_ami.amazon_linux_2023.id
  instance_type = var.instance_type
  key_name      = var.key_name

  vpc_security_group_ids = [aws_security_group.bastion.id]
  subnet_id              = aws_subnet.public[1].id

  monitoring                  = false
  user_data_replace_on_change = true

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true
  }

  user_data = <<-EOF
#!/bin/bash
exec > >(tee /var/log/user-data.log)
exec 2>&1

echo "=== SERVER-4: Bastion Host Setup ==="
echo "Timestamp: $(date)"

${local.common_setup}

# Add unified service tagging (service + location)
# Modify the inline tags list to add service and location tags
echo "=== Adding Unified Service Tags ==="
sed -i "s/tags: \[/tags: ['service:bastion', 'location:portal', /" /etc/datadog-agent/datadog.yaml
systemctl restart datadog-agent

# Install useful tools for administration
echo "=== Installing Admin Tools ==="
$INSTALL_CMD htop curl wget net-tools mysql telnet nc

# Configure SSH for internal server access
echo "=== Configuring SSH Access to Internal Servers ==="

# Create SSH directory and set permissions
mkdir -p /home/ec2-user/.ssh
chmod 700 /home/ec2-user/.ssh

# Write the private key for internal server access
cat > /home/ec2-user/.ssh/bastion-internal-key << 'SSHKEY'
${tls_private_key.bastion_internal.private_key_pem}
SSHKEY

# Set proper permissions
chmod 600 /home/ec2-user/.ssh/bastion-internal-key
chown ec2-user:ec2-user /home/ec2-user/.ssh/bastion-internal-key

# Create SSH config for easy access to internal servers
cat > /home/ec2-user/.ssh/config << 'SSHCONFIG'
Host web
    HostName ${aws_instance.web_server.private_ip}
    User ec2-user
    IdentityFile ~/.ssh/bastion-internal-key
    StrictHostKeyChecking no
    UserKnownHostsFile=/dev/null

Host app
    HostName ${aws_instance.app_server.private_ip}
    User ec2-user
    IdentityFile ~/.ssh/bastion-internal-key
    StrictHostKeyChecking no
    UserKnownHostsFile=/dev/null

Host db
    HostName ${aws_instance.db_server.private_ip}
    User ec2-user
    IdentityFile ~/.ssh/bastion-internal-key
    StrictHostKeyChecking no
    UserKnownHostsFile=/dev/null
SSHCONFIG

# Set proper permissions
chmod 600 /home/ec2-user/.ssh/config
chown ec2-user:ec2-user /home/ec2-user/.ssh/config

echo "✅ SSH configuration complete"
echo "   - Private key: ~/.ssh/bastion-internal-key"
echo "   - SSH config: ~/.ssh/config"
echo "   - Access: ssh web | ssh app | ssh db"

echo "=== Setup Complete ==="
echo "Timestamp: $(date)"
EOF

  tags = {
    Name        = "server-4-bastion"
    Tier        = "Bastion"
    Environment = var.datadog_env
    Service     = "bastion"
    Role        = "bastion-host"
  }

  # Ensure bastion is created AFTER internal servers so their IPs are available
  depends_on = [
    aws_instance.web_server,
    aws_instance.app_server,
    aws_instance.db_server,
    aws_key_pair.bastion_internal
  ]
}

# Attach web server to ALB target group
resource "aws_lb_target_group_attachment" "web" {
  target_group_arn = aws_lb_target_group.web.arn
  target_id        = aws_instance.web_server.id
  port             = 80
}

