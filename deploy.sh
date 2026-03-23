#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BOOTSTRAP_DIR="$SCRIPT_DIR/terraform/bootstrap"
PROD_DIR="$SCRIPT_DIR/terraform/environments/prod"

# ── Load config ───────────────────────────────────────────────────────────────

if [ ! -f "$SCRIPT_DIR/config.sh" ]; then
  echo "Missing config.sh — copy config.sh.example and edit it."
  exit 1
fi
source "$SCRIPT_DIR/config.sh"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

step() { echo -e "\n${BLUE}[$1/6]${NC} $2"; }
ok()   { echo -e "${GREEN}  ✓ $1${NC}"; }
warn() { echo -e "${YELLOW}  ! $1${NC}"; }
fail() { echo -e "${RED}  ✗ $1${NC}"; exit 1; }

echo -e "${BLUE}"
echo "  ╔═══════════════════════════════════════╗"
echo "  ║   OpenClaw on AWS — Lightsail Deploy  ║"
echo "  ╚═══════════════════════════════════════╝"
echo -e "${NC}"
echo -e "  Region: ${BLUE}$REGION${NC}  Bundle: ${BLUE}$BUNDLE_ID${NC}"

# ── Preflight checks ─────────────────────────────────────────────────────────

step 1 "Checking prerequisites..."

command -v tofu >/dev/null 2>&1 || command -v terraform >/dev/null 2>&1 || \
  fail "Install OpenTofu (brew install opentofu) or Terraform"
command -v aws >/dev/null 2>&1 || fail "Install AWS CLI (brew install awscli)"
TF=$(command -v tofu 2>/dev/null || command -v terraform)
ok "Using: $TF"

if ! command -v session-manager-plugin >/dev/null 2>&1; then
  warn "session-manager-plugin not found — needed to connect via SSM"
  warn "Install: brew install --cask session-manager-plugin"
fi

aws sts get-caller-identity >/dev/null 2>&1 || fail "AWS credentials not configured. Run: aws configure"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ok "AWS Account: $ACCOUNT_ID"

# ── State backend ─────────────────────────────────────────────────────────────

step 2 "Setting up remote state backend (S3 + DynamoDB)..."

cd "$BOOTSTRAP_DIR"
$TF init -input=false >/dev/null 2>&1
if $TF plan -detailed-exitcode -input=false -var "region=$REGION" >/dev/null 2>&1; then
  ok "State backend already exists"
else
  $TF apply -auto-approve -input=false -var "region=$REGION"
  ok "State backend created"
fi

BUCKET=$($TF output -raw bucket_name)
TABLE=$($TF output -raw dynamodb_table_name)
ok "Bucket: $BUCKET | Lock table: $TABLE"

# ── Enable remote backend ─────────────────────────────────────────────────────

step 3 "Configuring remote state backend for prod..."

TERRAFORM_TF="$PROD_DIR/terraform.tf"

if grep -q '__BACKEND_PLACEHOLDER__' "$TERRAFORM_TF"; then
  cat > "$TERRAFORM_TF" <<EOF
terraform {
  required_version = ">=1.7.2"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.35.0"
    }
  }

  backend "s3" {
    bucket         = "$BUCKET"
    key            = "prod/terraform.tfstate"
    region         = "$REGION"
    encrypt        = true
    dynamodb_table = "$TABLE"
  }
}
EOF
  ok "Backend configured in terraform.tf"
else
  ok "Backend already configured"
fi

# ── Deploy infrastructure ─────────────────────────────────────────────────────

step 4 "Deploying OpenClaw infrastructure..."

cd "$PROD_DIR"
$TF init -input=false -migrate-state -force-copy 2>/dev/null || $TF init -input=false

$TF apply -auto-approve -input=false \
  -var "region=$REGION" \
  -var "availability_zone=$AVAILABILITY_ZONE" \
  -var "bundle_id=$BUNDLE_ID"

ok "Infrastructure deployed"

STATIC_IP=$($TF output -raw static_ip)
INSTANCE_NAME=$($TF output -raw instance_name)
ok "Instance: $INSTANCE_NAME"
ok "Static IP: $STATIC_IP"

# ── Enable SSM Advanced Tier (required for Session Manager on hybrid instances) ─

CURRENT_TIER=$(aws ssm get-service-setting \
  --setting-id "arn:aws:ssm:${REGION}:${ACCOUNT_ID}:servicesetting/ssm/managed-instance/activation-tier" \
  --query "ServiceSetting.SettingValue" --output text --region "$REGION" 2>/dev/null || echo "unknown")

if [ "$CURRENT_TIER" != "Advanced" ]; then
  aws ssm update-service-setting \
    --setting-id "arn:aws:ssm:${REGION}:${ACCOUNT_ID}:servicesetting/ssm/managed-instance/activation-tier" \
    --setting-value advanced --region "$REGION" >/dev/null 2>&1
  ok "SSM Advanced Tier enabled (required for Session Manager on Lightsail)"
else
  ok "SSM Advanced Tier already enabled"
fi

# ── Wait for SSM registration ─────────────────────────────────────────────────

step 5 "Waiting for instance to register with SSM (this takes a few minutes)..."

SSM_ACTIVATION_ID=$($TF output -raw ssm_activation_id)
MANAGED_ID=""
for i in $(seq 1 30); do
  MANAGED_ID=$(aws ssm describe-instance-information \
    --region "$REGION" \
    --filters "Key=ActivationIds,Values=$SSM_ACTIVATION_ID" \
    --query "InstanceInformationList[0].InstanceId" \
    --output text 2>/dev/null || true)

  if [ -n "$MANAGED_ID" ] && [ "$MANAGED_ID" != "None" ]; then
    PING=$(aws ssm describe-instance-information \
      --region "$REGION" \
      --filters "Key=InstanceIds,Values=$MANAGED_ID" \
      --query "InstanceInformationList[0].PingStatus" \
      --output text 2>/dev/null || true)
    if [ "$PING" = "Online" ]; then
      break
    fi
    echo -ne "\r  Instance $MANAGED_ID registered, waiting for Online status... (${i}/30)"
  else
    echo -ne "\r  Waiting for SSM registration... ${i}/30 (checking every 20s)"
  fi
  sleep 20
done

echo ""
if [ -n "$MANAGED_ID" ] && [ "$MANAGED_ID" != "None" ]; then
  ok "SSM Managed Instance: $MANAGED_ID"
else
  warn "Instance not yet registered. Bootstrap may still be running."
  warn "Check later: aws ssm describe-instance-information --region $REGION"
  MANAGED_ID="<pending>"
fi

# ── Summary ───────────────────────────────────────────────────────────────────

step 6 "Done!"

echo ""
echo -e "${GREEN}  ┌─────────────────────────────────────────────────┐"
echo -e "  │              Deploy Complete                     │"
echo -e "  └─────────────────────────────────────────────────┘${NC}"
echo ""
echo -e "  Instance:    ${BLUE}$INSTANCE_NAME${NC}"
echo -e "  Static IP:   ${BLUE}$STATIC_IP${NC}"
echo -e "  SSM ID:      ${BLUE}$MANAGED_ID${NC}"
echo ""
echo -e "  ${YELLOW}Connect via SSM:${NC}"
echo -e "  aws ssm start-session --target $MANAGED_ID --region $REGION"
echo ""
echo -e "  ${YELLOW}Next steps:${NC}"
echo -e "  1. Connect via SSM and verify OpenClaw is installed"
echo -e "  2. Set your secrets:"
echo -e "     aws ssm put-parameter --name '/openclaw/prod/llm_api_key' \\"
echo -e "       --value 'sk-...' --type SecureString --overwrite --region $REGION"
echo -e "  3. Set up OpenClaw: openclaw setup && openclaw configure"
echo -e "  4. Start the gateway: openclaw gateway"
echo ""
