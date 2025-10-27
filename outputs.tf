# ====================================================================================
# HOSPITAL ARCHITECTURE OUTPUTS
# ====================================================================================

# VPC and Network Outputs
output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "IDs of public subnets"
  value       = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  description = "IDs of private application subnets"
  value       = aws_subnet.private_app[*].id
}

output "private_db_subnet_ids" {
  description = "IDs of private database subnets"
  value       = aws_subnet.private_db[*].id
}

output "nat_gateway_ip" {
  description = "Public IP of NAT Gateway"
  value       = aws_eip.nat.public_ip
}

# EC2 Instance Outputs
output "web_server" {
  description = "Web server details"
  value = {
    name       = "server-1-web"
    id         = aws_instance.web_server.id
    public_ip  = aws_instance.web_server.public_ip
    private_ip = aws_instance.web_server.private_ip
    az         = aws_instance.web_server.availability_zone
  }
}

output "app_server" {
  description = "Application server details"
  value = {
    name       = "server-2-app"
    id         = aws_instance.app_server.id
    public_ip  = aws_instance.app_server.public_ip
    private_ip = aws_instance.app_server.private_ip
    az         = aws_instance.app_server.availability_zone
  }
}

output "db_server" {
  description = "Database server details"
  value = {
    name       = "server-3-db"
    id         = aws_instance.db_server.id
    public_ip  = aws_instance.db_server.public_ip
    private_ip = aws_instance.db_server.private_ip
    az         = aws_instance.db_server.availability_zone
  }
}

output "bastion_server" {
  description = "Bastion host details"
  value = {
    name       = "server-4-bastion"
    id         = aws_instance.bastion.id
    public_ip  = aws_instance.bastion.public_ip
    private_ip = aws_instance.bastion.private_ip
    az         = aws_instance.bastion.availability_zone
  }
}

# Load Balancer Outputs
output "alb_dns_name" {
  description = "DNS name of the internal ALB"
  value       = aws_lb.hospital.dns_name
}

output "alb_arn" {
  description = "ARN of the internal ALB"
  value       = aws_lb.hospital.arn
}

# Transit Gateway Outputs
output "transit_gateway_id" {
  description = "ID of the Transit Gateway"
  value       = aws_ec2_transit_gateway.hospital.id
}

# Hospital VPC Outputs
output "hospital_campus" {
  description = "Hospital Campus VPC details"
  value = {
    vpc_id             = aws_vpc.hospital_campus.id
    cidr_block         = aws_vpc.hospital_campus.cidr_block
    public_subnet_id   = aws_subnet.hospital_campus_public.id
    private_subnet_id  = aws_subnet.hospital_campus_private.id
    nat_gateway_ip     = aws_eip.hospital_campus_nat.public_ip
    tgw_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.hospital_campus.id
    client_instance_id = aws_instance.hospital_campus_client.id
    client_private_ip  = aws_instance.hospital_campus_client.private_ip
    client_public_ip   = aws_instance.hospital_campus_client.public_ip
  }
}

output "hospital_clinic" {
  description = "Hospital Clinic VPC details"
  value = {
    vpc_id             = aws_vpc.hospital_clinic.id
    cidr_block         = aws_vpc.hospital_clinic.cidr_block
    public_subnet_id   = aws_subnet.hospital_clinic_public.id
    private_subnet_id  = aws_subnet.hospital_clinic_private.id
    nat_gateway_ip     = aws_eip.hospital_clinic_nat.public_ip
    tgw_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.hospital_clinic.id
    client_instance_id = aws_instance.hospital_clinic_client.id
    client_private_ip  = aws_instance.hospital_clinic_client.private_ip
    client_public_ip   = aws_instance.hospital_clinic_client.public_ip
  }
}

# Application URLs
output "application_urls" {
  description = "URLs to access the hospital application"
  value = {
    load_balancer = "http://${aws_lb.hospital.dns_name}"
    web_server    = "http://${aws_instance.web_server.public_ip}"
    bastion_ssh   = "ssh ec2-user@${aws_instance.bastion.public_ip}"
  }
}

# Database Connection Info
output "database_connection" {
  description = "Database connection information"
  value = {
    host     = aws_instance.db_server.private_ip
    port     = 3306
    database = "hospital_db"
    user     = "hospital_app"
  }
}

output "ami_id" {
  description = "AMI ID used for instances"
  value       = data.aws_ami.amazon_linux_2023.id
}
