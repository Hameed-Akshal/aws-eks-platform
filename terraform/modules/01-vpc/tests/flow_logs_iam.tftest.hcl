mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }
}

variables {
  cluster_name         = "ci"
  availability_zones   = ["us-east-2a", "us-east-2b"]
  region               = "us-east-2"
  vpc_cidr             = "10.0.0.0/16"
  private_subnet_cidrs = ["10.0.0.0/24", "10.0.1.0/24"]
  public_subnet_cidrs  = ["10.0.2.0/24", "10.0.3.0/24"]
}

run "scope_flow_log_iam" {
  command = plan

  override_resource {
    target          = aws_cloudwatch_log_group.flow_logs[0]
    override_during = plan
    values = {
      arn = "arn:aws:logs:us-east-2:123456789012:log-group:/aws/vpc/ci/flow-logs"
    }
  }

  assert {
    condition = (
      jsondecode(aws_iam_role.flow_logs[0].assume_role_policy).Statement[0].Condition.StringEquals["aws:SourceAccount"] == "123456789012" &&
      jsondecode(aws_iam_role.flow_logs[0].assume_role_policy).Statement[0].Condition.ArnLike["aws:SourceArn"] == "arn:aws:ec2:us-east-2:123456789012:vpc-flow-log/*" &&
      length(jsondecode(aws_iam_role_policy.flow_logs[0].policy).Statement) == 3 &&
      toset(jsondecode(aws_iam_role_policy.flow_logs[0].policy).Statement[0].Action) == toset(["logs:CreateLogStream", "logs:PutLogEvents"]) &&
      jsondecode(aws_iam_role_policy.flow_logs[0].policy).Statement[1].Action == "logs:DescribeLogStreams" &&
      jsondecode(aws_iam_role_policy.flow_logs[0].policy).Statement[0].Resource == "arn:aws:logs:us-east-2:123456789012:log-group:/aws/vpc/ci/flow-logs:log-stream:*" &&
      jsondecode(aws_iam_role_policy.flow_logs[0].policy).Statement[1].Resource == "arn:aws:logs:us-east-2:123456789012:log-group:/aws/vpc/ci/flow-logs:*" &&
      jsondecode(aws_iam_role_policy.flow_logs[0].policy).Statement[2].Action == "logs:DescribeLogGroups" &&
      jsondecode(aws_iam_role_policy.flow_logs[0].policy).Statement[2].Resource == "*" &&
      jsondecode(aws_iam_role_policy.flow_logs[0].policy).Statement[2].Condition.StringEquals["aws:RequestedRegion"] == var.region
    )
    error_message = "Flow log trust and stream actions must stay scoped; only list permissions can use an unqualified resource wildcard."
  }
}

run "disabled_flow_logs" {
  command = plan

  variables {
    enable_vpc_flow_logs = false
  }

  assert {
    condition     = length(aws_iam_role_policy.flow_logs) == 0
    error_message = "Disabled flow logs must not create the delivery IAM policy."
  }
}
