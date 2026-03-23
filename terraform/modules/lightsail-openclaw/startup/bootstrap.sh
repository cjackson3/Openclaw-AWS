#!/bin/bash
set -eu

# ── SSM agent ────────────────────────────────────────────────────────────────
# Lightsail Ubuntu uses snap for SSM agent. The agent defaults to EC2 identity
# which fails on Lightsail, so we force OnPrem mode before registering.
sudo mkdir -p /etc/amazon/ssm
sudo tee /etc/amazon/ssm/amazon-ssm-agent.json > /dev/null <<'SSMCONF'
{
  "Identity": {
    "ConsumptionOrder": ["OnPrem"]
  }
}
SSMCONF

if ! snap services amazon-ssm-agent | grep -q 'active'; then
  snap stop amazon-ssm-agent || true
fi
snap stop amazon-ssm-agent || true

/snap/amazon-ssm-agent/current/amazon-ssm-agent -register -y \
  -id "${ssm_activation_id}" \
  -code "${ssm_activation_code}" \
  -region "${region}"

# The binary writes registration to /var/lib/amazon/ssm/ but snap reads
# from /var/snap/amazon-ssm-agent/current/ — copy it across.
cp /var/lib/amazon/ssm/registration /var/snap/amazon-ssm-agent/current/registration 2>/dev/null || true

snap start amazon-ssm-agent

# ── Node.js & zsh ────────────────────────────────────────────────────────────
if ! command -v node >/dev/null 2>&1; then
  curl -fsSL https://deb.nodesource.com/setup_${nodejs_version}.x | bash -
  apt-get install -y nodejs
fi
apt-get install -y zsh unzip make git
chsh -s /usr/bin/zsh ubuntu

# ── AWS CLI v2 ───────────────────────────────────────────────────────────────
if ! command -v aws >/dev/null 2>&1; then
  curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
  unzip -q /tmp/awscliv2.zip -d /tmp
  /tmp/aws/install
  rm -rf /tmp/awscliv2.zip /tmp/aws
fi

# ── Go ───────────────────────────────────────────────────────────────────────
if [ ! -f /usr/local/go/bin/go ]; then
  wget -P /tmp "https://go.dev/dl/go${go_version}.linux-amd64.tar.gz"
  rm -rf /usr/local/go
  tar -C /usr/local -xzf "/tmp/go${go_version}.linux-amd64.tar.gz"
  rm "/tmp/go${go_version}.linux-amd64.tar.gz"
  echo 'export PATH=$PATH:/usr/local/go/bin' > /etc/profile.d/go.sh
  echo 'export PATH=$PATH:$(/usr/local/go/bin/go env GOPATH)/bin' >> /etc/profile.d/go.sh
fi

# ── OpenClaw (installed globally via npm) ─────────────────────────────────────
if ! command -v openclaw >/dev/null 2>&1; then
  npm install -g openclaw || true
fi

# ── AWS credentials for ubuntu user ──────────────────────────────────────────
mkdir -p /home/ubuntu/.aws
echo "${creds_b64}" | base64 -d > /home/ubuntu/.aws/credentials
chown -R ubuntu:ubuntu /home/ubuntu/.aws
chmod 700 /home/ubuntu/.aws
chmod 600 /home/ubuntu/.aws/credentials

# ── ssm-user setup on first SSM login ────────────────────────────────────────
# ssm-user is only created when someone first connects via SSM Session Manager,
# so we can't configure it at boot. Instead, drop a profile script that runs
# once on first login to copy AWS credentials and set up the environment.
cat > /etc/profile.d/openclaw-ssm-setup.sh << 'SETUP'
if [ "$(whoami)" = "ssm-user" ] && [ ! -d "$HOME/.aws" ]; then
  if [ -f /home/ubuntu/.aws/credentials ]; then
    mkdir -p "$HOME/.aws"
    cp /home/ubuntu/.aws/credentials "$HOME/.aws/credentials"
    chmod 700 "$HOME/.aws"
    chmod 600 "$HOME/.aws/credentials"
  fi
fi
SETUP
chmod 644 /etc/profile.d/openclaw-ssm-setup.sh
