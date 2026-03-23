variable "app_name" {
  description = "Name of the application"
  type        = string
}

variable "environment" {
  description = "Deployment environment (e.g. prod, staging)"
  type        = string
}

variable "availability_zone" {
  description = "Lightsail availability zone for the instance"
  type        = string
}

variable "blueprint_id" {
  description = "Lightsail OS blueprint (e.g. ubuntu_22_04)"
  type        = string
  default     = "ubuntu_22_04"
}

variable "bundle_id" {
  description = "Lightsail instance bundle (size). small_3_0 = $12/mo, 2GB RAM, 2 vCPU"
  type        = string
  default     = "small_3_0"
}

variable "region" {
  description = "AWS region for the Lightsail instance"
  type        = string
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "allowed_cidrs" {
  description = "CIDR blocks allowed for HTTP/HTTPS access. Empty list disables public web access."
  type        = list(string)
  default     = []
}

variable "enable_ipv6" {
  description = "Enable IPv6 on the Lightsail instance"
  type        = bool
  default     = false
}

variable "nodejs_version" {
  description = "Node.js major version to install (e.g. 22)"
  type        = string
  default     = "22"
}

variable "go_version" {
  description = "Go version to install (e.g. 1.24.1)"
  type        = string
  default     = "1.24.1"
}
