package terraform.plan

deny[msg] {
  resource := input.resource_changes[_]
  resource.change.after.endpoint_public_access == true
  msg := sprintf("EKS cluster %q must not enable public endpoint access", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_security_group_rule"
  resource.change.after.type == "ingress"
  resource.change.after.cidr_blocks[_] == "0.0.0.0/0"
  msg := sprintf("Security group ingress %q must not allow 0.0.0.0/0", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_s3_bucket"
  resource.change.after.force_destroy == true
  msg := sprintf("S3 bucket %q must not enable force_destroy", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_ecr_repository"
  resource.change.after.image_tag_mutability != "IMMUTABLE"
  msg := sprintf("ECR repository %q must use immutable tags", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_eks_cluster"
  count(resource.change.after.encryption_config) == 0
  msg := sprintf("EKS cluster %q must encrypt Kubernetes Secrets", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_vpc"
  not resource.change.after.enable_dns_support
  msg := sprintf("VPC %q must enable DNS support", [resource.address])
}
