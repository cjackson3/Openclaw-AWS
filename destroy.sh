#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROD_DIR="$SCRIPT_DIR/terraform/environments/prod"

source "$SCRIPT_DIR/config.sh"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${RED}"
echo "  ╔═══════════════════════════════════════╗"
echo "  ║   OpenClaw on AWS — Teardown          ║"
echo "  ╚═══════════════════════════════════════╝"
echo -e "${NC}"

TF=$(command -v tofu 2>/dev/null || command -v terraform)

echo -e "${YELLOW}This will destroy all OpenClaw infrastructure in $REGION.${NC}"
echo -e "${YELLOW}The S3 state bucket will be kept (delete manually if needed).${NC}"
echo ""
read -p "  Type 'destroy' to confirm: " CONFIRM

if [ "$CONFIRM" != "destroy" ]; then
  echo "  Aborted."
  exit 0
fi

echo ""
echo -e "${BLUE}Destroying infrastructure...${NC}"

cd "$PROD_DIR"
$TF init -input=false >/dev/null 2>&1
$TF destroy -auto-approve -input=false \
  -var "region=$REGION" \
  -var "availability_zone=$AVAILABILITY_ZONE" \
  -var "bundle_id=$BUNDLE_ID"

# Clean up stale DynamoDB digest so redeploy doesn't hit state mismatch
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text 2>/dev/null || true)
BUCKET_NAME="openclaw-terraform-state-${ACCOUNT_ID}"
aws dynamodb delete-item \
  --table-name openclaw-terraform-locks \
  --key "{\"LockID\": {\"S\": \"${BUCKET_NAME}/prod/terraform.tfstate-md5\"}}" \
  --region "$REGION" 2>/dev/null || true

echo ""
echo -e "${GREEN}  ✓ Infrastructure destroyed.${NC}"
echo -e "${YELLOW}  Note: S3 state bucket and DynamoDB lock table were kept.${NC}"
echo -e "${YELLOW}  To remove them: cd terraform/bootstrap && $TF destroy${NC}"
echo ""
