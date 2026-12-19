mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { id = "us-east-2" }
  }
}

variables {
  cluster_name       = "mock"
  vpc_id             = "vpc-12345678"
  vpc_cidr           = "10.0.0.0/16"
  private_subnet_ids = ["subnet-12345678", "subnet-87654321"]
  scram_username     = "example"
  scram_password     = "mock-only"
}

run "rotation_off_by_default" {
  command = plan
  assert {
    condition     = length(aws_secretsmanager_secret_rotation.scram) == 0
    error_message = "Rotation requires explicit opt-in."
  }
}

run "scheduled_rotation" {
  command = plan
  variables {
    scram_rotation_lambda_arn = "arn:aws:lambda:us-east-2:123456789012:function:mock"
  }
  assert {
    condition     = !aws_secretsmanager_secret_rotation.scram[0].rotate_immediately
    error_message = "Rotation must be scheduled."
  }
}

run "foreign_function" {
  command = plan
  variables {
    scram_rotation_lambda_arn = "arn:aws:lambda:us-east-2:111111111111:function:mock"
  }
  expect_failures = [aws_secretsmanager_secret_rotation.scram]
}
