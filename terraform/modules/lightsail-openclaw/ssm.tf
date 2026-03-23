data "aws_caller_identity" "current" {
  provider = aws.region
}

resource "aws_ssm_activation" "lightsail_ssm" {
  provider           = aws.region
  name               = "${var.app_name}-${var.environment}-lightsail-ssm-activation"
  iam_role           = aws_iam_role.ssm_role.name
  registration_limit = 1
  expiration_date    = timeadd(plantimestamp(), "720h")
  depends_on         = [aws_iam_role_policy_attachment.ssm_attach]

  lifecycle {
    ignore_changes = [expiration_date]
  }
}

# Cleans up the SSM managed instance registration on terraform destroy,
# preventing orphaned entries in Systems Manager.
resource "terraform_data" "ssm_deregister" {
  input = {
    ssm_activation_id = aws_ssm_activation.lightsail_ssm.id
    region            = var.region
  }

  depends_on = [aws_lightsail_instance.main, aws_ssm_activation.lightsail_ssm]

  provisioner "local-exec" {
    when    = destroy
    command = <<-EOT
      for id in $(aws ssm describe-instance-information \
        --region "${self.input.region}" \
        --filters "Key=ActivationIds,Values=${self.input.ssm_activation_id}" \
        --query "InstanceInformationList[*].InstanceId" \
        --output text 2>/dev/null); do
        aws ssm deregister-managed-instance --instance-id "$id" \
          --region "${self.input.region}" 2>/dev/null || true
      done
    EOT
  }
}
