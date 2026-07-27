#!/bin/bash
# EC2 user-data script: installs Docker, pulls the image from ECR, and runs it
# as a systemd-managed container on port 80 -> 8080.
#
# Template variables (substituted by Terraform):
#   ${aws_region}   - e.g. us-east-1
#   ${ecr_image}    - full ECR image URI, e.g. 123456789012.dkr.ecr.us-east-1.amazonaws.com/hello-world-ecs:latest

set -eux

# Install Docker
dnf install -y docker
systemctl enable docker
systemctl start docker

# Authenticate to ECR and pull the image
aws ecr get-login-password --region ${aws_region} \
  | docker login --username AWS --password-stdin "$(echo ${ecr_image} | cut -d'/' -f1)"

docker pull ${ecr_image}

# Run the container, mapping host port 80 to container port 8080
docker run -d \
  --name hello-world-ecs \
  --restart unless-stopped \
  -p 80:8080 \
  ${ecr_image}
