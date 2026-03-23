resource "aws_iam_role" "ssm_role" {
  provider = aws.region
  name     = "${var.app_name}-${var.environment}-lightsail-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ssm.amazonaws.com"
      }
    }]
  })

  tags = merge(
    var.tags,
    {
      Name        = "${var.app_name}-${var.environment}-lightsail-ssm-role"
      Environment = var.environment
      ManagedBy   = "Terraform"
      Module      = "linux-lightsail"
    }
  )
}

resource "aws_iam_role_policy_attachment" "ssm_attach" {
  provider   = aws.region
  role       = aws_iam_role.ssm_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# IAM user + access key for the Lightsail instance.
# Lightsail lacks instance profiles, so static credentials are placed
# on the instance for tools that need AWS access (OpenClaw, gogcli, AWS CLI).

resource "aws_iam_user" "lightsail" {
  provider = aws.region
  name     = "${var.app_name}-${var.environment}-lightsail"

  tags = merge(
    var.tags,
    {
      Name        = "${var.app_name}-${var.environment}-lightsail"
      Environment = var.environment
      ManagedBy   = "Terraform"
      Module      = "linux-lightsail"
    }
  )
}

resource "aws_iam_access_key" "lightsail" {
  user = aws_iam_user.lightsail.name
}

# Tracks when the key was created. Running `tofu apply -replace=terraform_data.key_rotation`
# forces a new key + pushes updated credentials to the instance via SSM RunCommand.
resource "terraform_data" "key_rotation" {
  input = {
    access_key_id     = aws_iam_access_key.lightsail.id
    secret_access_key = aws_iam_access_key.lightsail.secret
    region            = var.region
    instance_name     = local.instance_name
  }

  depends_on = [aws_lightsail_instance.main, aws_ssm_activation.lightsail_ssm]

  provisioner "local-exec" {
    command = <<-EOT
      MANAGED_ID=$(aws ssm describe-instance-information \
        --region "${self.input.region}" \
        --filters "Key=tag:Name,Values=${self.input.instance_name}" \
        --query "InstanceInformationList[0].InstanceId" \
        --output text 2>/dev/null || true)

      if [ -n "$MANAGED_ID" ] && [ "$MANAGED_ID" != "None" ]; then
        CREDS=$(printf '[default]\naws_access_key_id = %s\naws_secret_access_key = %s\nregion = %s' \
          "${self.input.access_key_id}" "${self.input.secret_access_key}" "${self.input.region}")

        aws ssm send-command \
          --region "${self.input.region}" \
          --instance-ids "$MANAGED_ID" \
          --document-name "AWS-RunShellScript" \
          --parameters "commands=[
            'for dir in /home/ssm-user /home/ubuntu; do if [ -d \"\$dir\" ]; then mkdir -p \"\$dir/.aws\" && echo \"$CREDS\" > \"\$dir/.aws/credentials\" && chown -R \$(stat -c \"%U:%G\" \"\$dir\") \"\$dir/.aws\" && chmod 700 \"\$dir/.aws\" && chmod 600 \"\$dir/.aws/credentials\"; fi; done'
          ]" \
          --output text > /dev/null 2>&1
        echo "Credentials rotated on instance $MANAGED_ID"
      else
        echo "Instance not yet registered with SSM — credentials will be set on first boot"
      fi
    EOT
  }
}

resource "aws_iam_user_policy" "lightsail_ssm_read" {
  name = "${var.app_name}-${var.environment}-ssm-read"
  user = aws_iam_user.lightsail.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath"
        ]
        Resource = "arn:aws:ssm:${var.region}:*:parameter/${var.app_name}/${var.environment}/*"
        Condition = {
          IpAddress = {
            "aws:SourceIp" = "${aws_lightsail_static_ip.this.ip_address}/32"
          }
        }
      }
    ]
  })
}
