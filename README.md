# Hello World on AWS ECS (Fargate) — Spring Boot

A minimal Spring Boot "Hello World" app, containerized and deployed to **AWS ECS (Fargate)**
behind an Application Load Balancer, provisioned with Terraform. A `buildspec.yml` is
included so the same project can plug into a CI/CD pipeline (CodeBuild/CodePipeline).

## Project structure

```
hello-world-ecs/
├── pom.xml
├── Dockerfile
├── .dockerignore
├── buildspec.yml                 # CodeBuild build spec (build + push to ECR)
├── src/main/java/com/example/helloworld/
│   ├── HelloWorldApplication.java
│   └── HelloController.java
├── src/main/resources/application.properties
├── ecs/
│   └── task-definition.json      # Standalone task def (for manual/CLI deploys)
├── terraform/                    # ECS option: VPC, ECR, ALB, ECS cluster + service
│   ├── main.tf
│   ├── variables.tf
│   ├── network.tf
│   ├── security_groups.tf
│   ├── ecr.tf
│   ├── iam.tf
│   ├── alb.tf
│   ├── ecs.tf
│   └── outputs.tf
├── ec2/                          # EC2 option: run the app directly on a VM
│   ├── user-data.sh.tpl          # Docker-based bootstrap (used by terraform-ec2)
│   ├── hello-world-ecs.service   # systemd unit for running the jar directly
│   └── deploy.sh                 # scp + systemd deploy script (no Docker needed)
└── terraform-ec2/                # EC2 option: VPC, security group, EC2 instance
    ├── main.tf
    ├── variables.tf
    ├── network.tf
    ├── security_group.tf
    ├── iam.tf
    ├── instance.tf
    └── outputs.tf
```

## Prerequisites

- An active AWS account with credentials configured (`aws configure`)
- Docker installed locally
- Terraform >= 1.5
- Java 17 + Maven (only needed if you want to run/test locally without Docker)

## 1. Run locally (optional sanity check)

```bash
mvn clean package
java -jar target/hello-world-ecs.jar
# visit http://localhost:8080
```

## 2. Provision the AWS infrastructure with Terraform

This creates a VPC with 2 public subnets, an ECR repository, an ECS Fargate cluster,
an Application Load Balancer, security groups, and the IAM execution role.

```bash
cd terraform
terraform init
terraform apply
```

Note the `ecr_repository_url` output — you'll push your image there next.

## 3. Build and push the Docker image to ECR

```bash
# From the project root
REGION=us-east-1
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REPO_URL=$(cd terraform && terraform output -raw ecr_repository_url)

aws ecr get-login-password --region $REGION \
  | docker login --username AWS --password-stdin $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com

docker build -t hello-world-ecs .
docker tag hello-world-ecs:latest $REPO_URL:latest
docker push $REPO_URL:latest
```

## 4. Point the ECS service at your image

The first `terraform apply` deploys a service pointing at `:latest` in the repo you just
created, so pushing the image above and forcing a new deployment is usually enough:

```bash
aws ecs update-service \
  --cluster hello-world-ecs-cluster \
  --service hello-world-ecs-service \
  --force-new-deployment \
  --region $REGION
```

Alternatively, set `container_image` explicitly in `terraform/variables.tf` (or via
`-var="container_image=$REPO_URL:latest"`) and re-run `terraform apply`.

## 5. Test it

```bash
terraform -chdir=terraform output alb_dns_name
curl $(terraform -chdir=terraform output -raw alb_dns_name)
# -> Hello World from AWS ECS! Served by container: <task-id>
```

It can take 1–2 minutes for the ALB health checks to pass after the first deployment.

## 6. (Optional) Wire up CI/CD

`buildspec.yml` is ready to drop into an AWS CodeBuild project that's triggered by
CodePipeline on every commit:
1. CodeCommit/GitHub source stage → triggers on push
2. CodeBuild stage → runs `buildspec.yml` (builds image, pushes to ECR, writes `imagedefinitions.json`)
3. Deploy stage → ECS deploy action, using the `imagedefinitions.json` artifact to update the service

## 7. Tear down

```bash
cd terraform
terraform destroy
```

## Deploying to a single EC2 instance instead

If you'd rather run this on a plain EC2 instance than ECS, there are two ways to do it —
pick whichever matches how you want to learn/deploy.

### Option A: Docker on EC2 (pulls the image from ECR), via Terraform

This provisions its own small VPC, security group (80 + 22 open), IAM role (so the
instance can pull from ECR), and an EC2 instance that installs Docker and runs your
container on boot.

1. Build and push the image to ECR first (same as the ECS steps 2–3 above), or reuse
   the repo/image from the ECS deployment.
2. Provision the instance:

   ```bash
   cd terraform-ec2
   terraform init
   terraform apply \
     -var="key_pair_name=<your-ec2-key-pair>" \
     -var="ecr_image=<account>.dkr.ecr.<region>.amazonaws.com/hello-world-ecs:latest"
   ```

3. Wait ~1–2 minutes for the instance to boot and pull the image, then visit:

   ```bash
   terraform -chdir=terraform-ec2 output app_url
   ```

4. Tear down with `terraform destroy` when done.

### Option B: Run the jar directly on EC2 (no Docker), via systemd

Good if you want to see the app run as a plain Linux process rather than a container.

1. Launch any Amazon Linux 2023 EC2 instance yourself (console or CLI), open port 80
   and 22 in its security group, and note its public IP plus your `.pem` key path.
2. From this project's root, run:

   ```bash
   chmod +x ec2/deploy.sh
   ./ec2/deploy.sh <ec2-public-ip> /path/to/key.pem
   ```

   This builds the jar locally, copies it and `ec2/hello-world-ecs.service` to the
   instance over SSH, installs it as a systemd service on port 80, and starts it.
3. Visit `http://<ec2-public-ip>` — you should see the Hello World response.
4. To redeploy after a code change, just re-run the same `deploy.sh` command.

## Notes

- The ECS tasks run in **public subnets with public IPs** (no NAT gateway) to keep the
  project simple and low-cost. For a production setup, move tasks to private subnets
  with a NAT gateway for outbound access.
- `ecs/task-definition.json` is provided separately for anyone who wants to register the
  task and create the service manually via the AWS CLI/Console instead of Terraform —
  replace `<ACCOUNT_ID>` and `<REGION>` before use.
