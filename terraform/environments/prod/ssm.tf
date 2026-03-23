# SSM Parameter Store — secrets for the OpenClaw instance.
# Values are placeholders; set real values via CLI or CI/CD pipeline:
#   aws ssm put-parameter --name "/openclaw/prod/llm_api_key" --value "sk-..." --type SecureString --overwrite

resource "aws_ssm_parameter" "llm_api_key" {
  name        = "/openclaw/prod/llm_api_key"
  description = "API key for the LLM provider (Anthropic, OpenAI, etc.)"
  type        = "SecureString"
  value       = "REPLACE_ME"

  tags = local.default_tags

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "slack_bot_token" {
  name        = "/openclaw/prod/slack_bot_token"
  description = "Slack Bot OAuth token for messaging channel"
  type        = "SecureString"
  value       = "REPLACE_ME"

  tags = local.default_tags

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "slack_app_token" {
  name        = "/openclaw/prod/slack_app_token"
  description = "Slack App-level token for socket mode"
  type        = "SecureString"
  value       = "REPLACE_ME"

  tags = local.default_tags

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "github_deploy_key" {
  name        = "/openclaw/prod/github_deploy_key"
  description = "GitHub deploy key for pulling OpenClaw config repo"
  type        = "SecureString"
  value       = "REPLACE_ME"

  tags = local.default_tags

  lifecycle {
    ignore_changes = [value]
  }
}
