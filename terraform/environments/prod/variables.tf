variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-central-1"
}

variable "availability_zone" {
  description = "Lightsail availability zone"
  type        = string
  default     = "eu-central-1a"
}

variable "bundle_id" {
  description = "Lightsail bundle ID"
  type        = string
  default     = "small_3_0"
}
