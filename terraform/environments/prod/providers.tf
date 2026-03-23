provider "aws" {
  region = var.region

  default_tags {
    tags = local.default_tags
  }
}

provider "aws" {
  alias  = "region"
  region = var.region

  default_tags {
    tags = local.default_tags
  }
}
