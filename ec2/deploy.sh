#!/bin/bash
# Builds the jar locally and deploys it to an EC2 instance running Amazon Linux,
# using the systemd unit at ec2/hello-world-ecs.service (no Docker required).
#
# Usage: ./ec2/deploy.sh <ec2-public-ip-or-dns> <path-to-ssh-key.pem>

set -euo pipefail

HOST="${1:?Usage: $0 <ec2-host> <ssh-key.pem>}"
KEY="${2:?Usage: $0 <ec2-host> <ssh-key.pem>}"
USER="ec2-user"

echo "==> Building jar"
mvn -q clean package -DskipTests

echo "==> Copying jar and systemd unit to $HOST"
ssh -i "$KEY" "$USER@$HOST" "sudo mkdir -p /opt/hello-world-ecs && sudo chown $USER /opt/hello-world-ecs"
scp -i "$KEY" target/hello-world-ecs.jar "$USER@$HOST:/opt/hello-world-ecs/hello-world-ecs.jar"
scp -i "$KEY" ec2/hello-world-ecs.service "$USER@$HOST:/tmp/hello-world-ecs.service"

echo "==> Installing systemd service and restarting app"
ssh -i "$KEY" "$USER@$HOST" '
  sudo mv /tmp/hello-world-ecs.service /etc/systemd/system/hello-world-ecs.service
  sudo systemctl daemon-reload
  sudo systemctl enable hello-world-ecs
  sudo systemctl restart hello-world-ecs
  sleep 3
  sudo systemctl status hello-world-ecs --no-pager
'

echo "==> Done. Visit: http://$HOST"
