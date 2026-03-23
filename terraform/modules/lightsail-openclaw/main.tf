terraform {
  required_version = ">=1.7.2"

  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = "~> 5.35.0"
      configuration_aliases = [aws.region]
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5.0"
    }
  }
}
