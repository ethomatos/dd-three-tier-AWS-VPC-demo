# ═══════════════════════════════════════════════════════════════════════════
# Datadog Synthetic Monitoring - Private Locations
# ═══════════════════════════════════════════════════════════════════════════

# Private Location for Hospital Campus
resource "datadog_synthetics_private_location" "hospital_campus" {
  name        = "Hospital Campus"
  description = "Private location for Hospital Campus VPC (10.201.0.0/16) - monitors internal applications via Transit Gateway"
  tags        = ["env:${var.datadog_env}", "location:campus", "vpc:hospital_campus", "availability:true", "performance:true", "ddmonitor:true"]
}

# Private Location for Hospital Clinic
resource "datadog_synthetics_private_location" "hospital_clinic" {
  name        = "Hospital Clinic"
  description = "Private location for Hospital Clinic VPC (10.202.0.0/16) - monitors internal applications via Transit Gateway"
  tags        = ["env:${var.datadog_env}", "location:clinic", "vpc:hospital_clinic", "availability:true", "performance:true", "ddmonitor:true"]
}

# Output the Private Location IDs for reference
output "datadog_private_location_campus" {
  description = "Datadog Private Location ID for Hospital Campus"
  value       = datadog_synthetics_private_location.hospital_campus.id
}

output "datadog_private_location_clinic" {
  description = "Datadog Private Location ID for Hospital Clinic"
  value       = datadog_synthetics_private_location.hospital_clinic.id
}

output "datadog_private_location_campus_config" {
  description = "Datadog Private Location configuration key for Hospital Campus (sensitive)"
  value       = datadog_synthetics_private_location.hospital_campus.config
  sensitive   = true
}

output "datadog_private_location_clinic_config" {
  description = "Datadog Private Location configuration key for Hospital Clinic (sensitive)"
  value       = datadog_synthetics_private_location.hospital_clinic.config
  sensitive   = true
}







