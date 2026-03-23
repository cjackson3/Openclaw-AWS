# OpenClaw on AWS (Lightsail + Terraform)

Deploy [OpenClaw](https://openclaw.ai) on AWS Lightsail with Terraform — secure by default, managed via SSM (no SSH keys).

## Architecture

```
┌─────────────────────────────────────────────────┐
│  AWS Lightsail Instance (Ubuntu 22.04)          │
│                                                 │
│  ┌──────────────┐  ┌────────────┐              │
│  │  OpenClaw    │──│  Skills &  │──► AWS / Gmail│![1773018608628](image/README/1773018608628.png)![1773018612781](image/README/1773018612781.png)![1773018613845](image/README/1773018613845.png)![1773018614314](image/README/1773018614314.png)![1773018615346](image/README/1773018615346.png)
│  │  Bot Core    │  │  Tools     │     / Notion  │
│  └──────┬───────┘  └────────────┘              │
│         │                                       │
│  ┌──────┴───────┐                              │
│  │ Local Memory │  Node.js · Go · Docker       │
│  │ (Files/DB)   │                              │
│  └──────────────┘                              │
└──────────────────┬──────────────────────────────┘
                   │
         AWS Systems Manager (SSM)
              Session Manager
```

## Prerequisites

Install these before running `deploy.sh`:

| Tool | Install | Purpose |
|------|---------|---------|
| [OpenTofu](https://opentofu.org/docs/intro/install/) >= 1.7 | `brew install opentofu` | Infrastructure as Code (or Terraform >= 1.5) |
| [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | `brew install awscli` | Interact with AWS |
| [Session Manager Plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) | `brew install --cask session-manager-plugin` | Connect to your instance via SSM |
| AWS credentials configured | `aws configure` | Your access key, secret key, and default region |

## Quick Start

**1. Configure** — edit `config.sh` with your preferred region:

```bash
REGION="us-east-1"
AVAILABILITY_ZONE="us-east-1a"
BUNDLE_ID="small_3_0"           # $12/mo — 2GB RAM, 2 vCPU, 60GB SSD
```

**2. Deploy:**

```bash
./deploy.sh
```

The script handles everything:
1. Checks prerequisites (tofu/terraform, AWS CLI, credentials)
2. Creates an encrypted S3 backend for Terraform state
3. Deploys the Lightsail instance, IAM roles, SSM activation
4. Enables SSM Advanced Tier (required for Session Manager on Lightsail)
5. Waits for the instance to register with SSM
6. Prints connection details and next steps

**3. Connect:**

```bash
aws ssm start-session --target <MANAGED_INSTANCE_ID> --region <REGION>
```

The exact command is printed at the end of `deploy.sh`.

## After Deploy — Setting Up Secrets

### LLM API Key

You need an API key from your LLM provider (e.g. [Anthropic](https://console.anthropic.com/), [OpenAI](https://platform.openai.com/)):

```bash
aws ssm put-parameter \
  --name "/openclaw/prod/llm_api_key" \
  --value "sk-ant-..." \
  --type SecureString --overwrite --region us-east-1
```

### Slack Bot Token & App Token

To connect OpenClaw to Slack you need a Slack App with two tokens. The easiest way is using a manifest.

**Step 1 — Create the Slack App from a manifest:**

1. Go to [api.slack.com/apps](https://api.slack.com/apps) → **Create New App** → **From an app manifest**
2. Select your workspace
3. Switch to the **JSON** tab and paste this manifest:

```json
{
  "display_information": {
    "name": "OpenClaw",
    "description": "OpenClaw AI agent"
  },
  "features": {
    "bot_user": {
      "display_name": "OpenClaw",
      "always_online": false
    },
    "app_home": {
      "messages_tab_enabled": true,
      "messages_tab_read_only_enabled": false
    },
    "slash_commands": [
      {
        "command": "/openclaw",
        "description": "Send a message to OpenClaw",
        "should_escape": false
      }
    ]
  },
  "oauth_config": {
    "scopes": {
      "bot": [
        "chat:write",
        "channels:history",
        "channels:read",
        "groups:history",
        "im:history",
        "mpim:history",
        "users:read",
        "app_mentions:read",
        "reactions:read",
        "reactions:write",
        "pins:read",
        "pins:write",
        "emoji:read",
        "commands",
        "files:read",
        "files:write"
      ]
    }
  },
  "settings": {
    "socket_mode_enabled": true,
    "event_subscriptions": {
      "bot_events": [
        "app_mention",
        "message.channels",
        "message.groups",
        "message.im",
        "message.mpim",
        "reaction_added",
        "reaction_removed",
        "member_joined_channel",
        "member_left_channel",
        "channel_rename",
        "pin_added",
        "pin_removed"
      ]
    }
  }
}
```

4. Click **Create**

**Step 2 — Enable DMs in App Home:**

1. Go to **App Home** in the sidebar
2. Under **Show Tabs**, make sure **Messages Tab** is enabled
3. Check **"Allow users to send Slash commands and messages from the messages tab"**

**Step 3 — Install the app:**

1. Go to **OAuth & Permissions** → click **Install to Workspace** → **Allow**

**Step 4 — Get your two tokens:**

| Token | Where to find it |
|-------|-----------------|
| Bot Token (`xoxb-...`) | **OAuth & Permissions** → Bot User OAuth Token |
| App Token (`xapp-...`) | **Basic Information** → App-Level Tokens → **Generate Token** → name it "socket" → add `connections:write` scope → **Generate** |

**Step 5 — Store the tokens (optional — you can also enter them during `openclaw init`):**

```bash
aws ssm put-parameter \
  --name "/openclaw/prod/slack_bot_token" \
  --value "xoxb-..." \
  --type SecureString --overwrite --region us-east-1

aws ssm put-parameter \
  --name "/openclaw/prod/slack_app_token" \
  --value "xapp-..." \
  --type SecureString --overwrite --region us-east-1
```

### Configure & Start OpenClaw

Connect to the instance via SSM, then:

```bash
openclaw setup       # initialize local config and agent workspace
openclaw configure   # interactive wizard for credentials, channels, and agent defaults
openclaw gateway     # start the gateway
```

During `openclaw configure`, it will ask for your LLM provider, Slack tokens, etc. — you can paste them directly when prompted instead of using Parameter Store.

## What Gets Deployed

| Resource | Purpose |
|----------|---------|
| Lightsail Instance | Ubuntu 22.04, 2 vCPU, 2GB RAM ($12/mo) |
| Static IP | Consistent public IP |
| Firewall | Locked down by default (no inbound ports needed) |
| IAM Role | SSM access for the instance |
| IAM User + Key | AWS credentials scoped to instance IP only |
| SSM Hybrid Activation | Registers Lightsail as an SSM managed node |
| SSM Advanced Tier | Required for Session Manager on hybrid instances (~$5/mo) |
| SSM Parameters | Encrypted storage for API keys & tokens |
| S3 + DynamoDB | Encrypted remote Terraform state + locking |

**Estimated monthly cost:** ~$17 ($12 Lightsail + $5 SSM Advanced Tier)

## Security

- **No SSH** — access is via SSM Session Manager only (no keys, no open ports)
- **Encrypted state** — Terraform state stored in S3 with KMS encryption
- **State locking** — DynamoDB prevents concurrent applies
- **IP-locked credentials** — IAM access keys only work from the instance's static IP
- **Scoped permissions** — IAM user can only read SSM Parameter Store under `/openclaw/prod/*`
- **Key rotation** — rotate credentials anytime:

```bash
cd terraform/environments/prod
tofu apply -replace=module.openclaw.terraform_data.key_rotation
```

## Project Structure

```
├── config.sh                        # Region, AZ, instance size
├── deploy.sh                        # One-command deploy
├── destroy.sh                       # One-command teardown
├── terraform/
│   ├── bootstrap/                   # S3 state backend (auto-managed)
│   │   └── main.tf
│   ├── environments/
│   │   └── prod/
│   │       ├── main.tf              # Module instantiation & tags
│   │       ├── providers.tf         # AWS provider config
│   │       ├── terraform.tf         # Backend + version constraints
│   │       ├── variables.tf         # Environment variables
│   │       └── ssm.tf              # SSM Parameter Store secrets
│   └── modules/
│       └── lightsail-openclaw/
│           ├── main.tf              # Terraform/provider block
│           ├── lightsail.tf         # Instance, static IP, firewall
│           ├── iam.tf              # IAM role, user, key rotation
│           ├── ssm.tf             # SSM activation + cleanup
│           ├── _output.tf         # Module outputs
│           ├── variables.tf       # Module inputs
│           └── startup/
│               └── bootstrap.sh   # Instance bootstrap script
```

## Teardown

```bash
./destroy.sh
```

This removes all infrastructure but keeps the S3 state bucket. To fully clean up:

```bash
cd terraform/bootstrap && tofu destroy -var "region=us-east-1"
```
