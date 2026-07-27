variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name prefix used for all resources"
  type        = string
  default     = "hello-world-ec2"
}

variable "vpc_cidr" {
  type    = string
  default = "10.1.0.0/16"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.1.1.0/24"
}

variable "instance_type" {
  description = "EC2 instance size"
  type        = string
  default     = "t3.micro"
}

variable "key_pair_name" {
  description = "Name of an existing EC2 key pair, for SSH access"
  type        = string
}

variable "ecr_image" {
  description = "Full ECR image URI to run, e.g. 123456789012.dkr.ecr.us-east-1.amazonaws.com/hello-world-ecs:latest"
  type        = string
}

variable "ssh_allowed_cidr" {
  description = "CIDR allowed to SSH into the instance (lock this down to your IP in production)"
  type        = string
  default     = "0.0.0.0/0"
}
