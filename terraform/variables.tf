variable "aws_region" {
    default = "us-east-1"
}

variable "project_name" {
    default = "mern-app"
}

variable "instance_type" {
    default = "t3.micro"
}

variable "key_name" {
    description = "Your EC2 key pair name"
    default = "mern-app-key"
}

variable "environment" {
  description = "Environment (dev/staging/prod)"
  default     = "dev"
}