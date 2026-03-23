locals {
  instance_name = "${var.app_name}-${var.environment}-lightsail"

  aws_credentials_content = join("\n", [
    "[default]",
    "aws_access_key_id = ${aws_iam_access_key.lightsail.id}",
    "aws_secret_access_key = ${aws_iam_access_key.lightsail.secret}",
    "region = ${var.region}"
  ])

  aws_credentials_b64 = base64encode(local.aws_credentials_content)

  bootstrap_script = templatefile("${path.module}/startup/bootstrap.sh", {
    ssm_activation_id   = aws_ssm_activation.lightsail_ssm.id
    ssm_activation_code = aws_ssm_activation.lightsail_ssm.activation_code
    region              = var.region
    creds_b64           = local.aws_credentials_b64
    nodejs_version      = var.nodejs_version
    go_version          = var.go_version
  })
}

resource "aws_lightsail_instance" "main" {
  provider          = aws.region
  name              = local.instance_name
  availability_zone = var.availability_zone
  blueprint_id      = var.blueprint_id
  bundle_id         = var.bundle_id
  user_data         = local.bootstrap_script

  tags = merge(
    var.tags,
    {
      Name        = local.instance_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      Module      = "linux-lightsail"
    }
  )

  depends_on = [aws_iam_access_key.lightsail]

  lifecycle {
    ignore_changes = [user_data]
  }
}

# --- Static IP ---

resource "aws_lightsail_static_ip" "this" {
  name = "${local.instance_name}-ip"
}

resource "aws_lightsail_static_ip_attachment" "this" {
  static_ip_name = aws_lightsail_static_ip.this.name
  instance_name  = aws_lightsail_instance.main.name
}

# --- Firewall Rules ---
# Only created when allowed_cidrs is set (e.g. for webhook endpoints).
# When absent, Lightsail defaults apply — but SSM uses outbound only,
# and Slack socket mode doesn't need inbound ports.

resource "aws_lightsail_instance_public_ports" "this" {
  count         = length(var.allowed_cidrs) > 0 ? 1 : 0
  instance_name = aws_lightsail_instance.main.name

  port_info {
    protocol  = "tcp"
    from_port = 443
    to_port   = 443
    cidrs     = var.allowed_cidrs
  }

  port_info {
    protocol  = "tcp"
    from_port = 80
    to_port   = 80
    cidrs     = var.allowed_cidrs
  }
}
