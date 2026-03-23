locals {
  default_tags = {
    Project     = "openclaw"
    Environment = "prod"
    ManagedBy   = "terraform"
  }
}

module "openclaw" {
  source = "../../modules/lightsail-openclaw"

  app_name    = "openclaw"
  environment = "prod"

  availability_zone = var.availability_zone
  blueprint_id      = "ubuntu_22_04"
  bundle_id         = var.bundle_id
  region            = var.region

  tags = local.default_tags

  providers = {
    aws.region = aws.region
  }
}
