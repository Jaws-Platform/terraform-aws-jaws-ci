mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }
}

variables {
  name           = "acme-technologies-rusty-chess-ci-task-task-launch"
  project        = "rusty-chess"
  instance_types = ["c8a.xlarge", "c8a.2xlarge"]
  name_root      = "acme-technologies"
}

# Every launch must come from a launch template tagged for the project's task
# runner: the instance statement requires the ec2:LaunchTemplate key, and the
# template statement requires the template's tags.
run "launches_only_from_the_project_template" {
  command = plan

  assert {
    condition = (
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunFromProjectTemplate"][0].Resource == "arn:aws:ec2:us-east-1:123456789012:launch-template/*" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunFromProjectTemplate"][0].Condition.StringEquals["aws:ResourceTag/Project"] == "rusty-chess" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunFromProjectTemplate"][0].Condition.StringEquals["aws:ResourceTag/Component"] == "task-runner"
    )
    error_message = "the template must carry the project's task-runner tags"
  }

  assert {
    condition = (
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Resource == "arn:aws:ec2:us-east-1:123456789012:instance/*" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Condition.ArnLike["ec2:LaunchTemplate"] == "arn:aws:ec2:us-east-1:123456789012:launch-template/*" &&
      jsonencode([for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Condition.StringEquals["ec2:InstanceType"]) == jsonencode(["c8a.xlarge", "c8a.2xlarge"]) &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Condition.StringEquals["aws:RequestTag/Project"] == "rusty-chess" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Condition.StringEquals["aws:RequestTag/Purpose"] == "ci-task"
    )
    error_message = "instances: from a template, allow-listed types, tagged for the project's tasks"
  }

  assert {
    condition = (
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskVolumes"][0].Condition.StringEquals["aws:RequestTag/Purpose"] == "ci-task" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunFromAmazonImages"][0].Resource == "arn:aws:ec2:us-east-1::image/*" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunFromAmazonImages"][0].Condition.StringEquals["ec2:Owner"] == "amazon"
    )
    error_message = "volumes are tagged; images are Amazon's own"
  }

  assert {
    condition = (
      jsonencode(sort([for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunInProjectNetwork"][0].Resource)) == jsonencode(sort(["arn:aws:ec2:us-east-1:123456789012:subnet/*", "arn:aws:ec2:us-east-1:123456789012:security-group/*"])) &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunInProjectNetwork"][0].Condition.StringEquals["aws:ResourceTag/Project"] == "rusty-chess"
    )
    error_message = "only the project's subnets and security groups"
  }

  assert {
    condition     = !anytrue([for r in flatten([for s in jsondecode(aws_iam_policy.this.policy).Statement : tolist(flatten([s.Resource]))]) : strcontains(r, "key-pair")])
    error_message = "task instances have no SSH key"
  }
}

run "passes_only_the_task_role_to_ec2" {
  command = plan

  assert {
    condition = (
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "PassTaskRole"][0].Resource == ["arn:aws:iam::123456789012:role/acme-technologies-rusty-chess-task"] &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "PassTaskRole"][0].Condition.StringEquals["iam:PassedToService"] == "ec2.amazonaws.com"
    )
    error_message = "only the task instance role, only to EC2"
  }

  assert {
    condition     = !anytrue([for a in flatten([for s in jsondecode(aws_iam_policy.this.policy).Statement : tolist(flatten([s.Action]))]) : startswith(a, "iam:") && a != "iam:PassRole"])
    error_message = "no other IAM action"
  }
}

run "passes_each_profile_role" {
  command = plan

  variables {
    profiles = ["cpu", "gpu"]
  }

  assert {
    condition = [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "PassTaskRole"][0].Resource == [
      "arn:aws:iam::123456789012:role/acme-technologies-rusty-chess-task",
      "arn:aws:iam::123456789012:role/acme-technologies-rusty-chess-task-gpu",
    ]
    error_message = "each profile's instance role, and no other"
  }
}

run "rejects_malformed_profile" {
  command = plan

  variables {
    profiles = ["GPU"]
  }

  expect_failures = [var.profiles]
}

run "touches_only_task_instances" {
  command = plan

  assert {
    condition = (
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "TerminateTaskInstances"][0].Condition.StringEquals["aws:ResourceTag/Purpose"] == "ci-task" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "TerminateTaskInstances"][0].Condition.StringEquals["aws:ResourceTag/Project"] == "rusty-chess" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "SendTaskCommands"][0].Condition.StringEquals["ssm:resourceTag/Purpose"] == "ci-task" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "SendTaskCommands"][0].Condition.StringEquals["ssm:resourceTag/Project"] == "rusty-chess" &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "UseRunShellScript"][0].Resource == "arn:aws:ssm:us-east-1::document/AWS-RunShellScript"
    )
    error_message = "terminate and send commands only to the project's task instances (never the bot)"
  }

  assert {
    condition     = [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "TagOnLaunch"][0].Condition.StringEquals["ec2:CreateAction"] == "RunInstances"
    error_message = "tags only with the launch"
  }
}

run "reads_only_its_output" {
  command = plan

  assert {
    condition = (
      jsonencode([for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "ReadTaskOutput"][0].Resource) == jsonencode([
        "arn:aws:logs:us-east-1:123456789012:log-group:/acme-technologies/rusty-chess/tasks",
        "arn:aws:logs:us-east-1:123456789012:log-group:/acme-technologies/rusty-chess/tasks:*",
        "arn:aws:s3:::acme-technologies-rusty-chess-tasks/tasks/*",
      ]) &&
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "ListTaskOutput"][0].Condition.StringLike["s3:prefix"] == "tasks/*"
    )
    error_message = "the task log group and the task results prefix only"
  }

  assert {
    condition     = !anytrue([for a in flatten([for s in jsondecode(aws_iam_policy.this.policy).Statement : tolist(flatten([s.Action]))]) : contains(["s3:PutObject", "s3:DeleteObject", "ec2:CreateLaunchTemplate", "ec2:ModifyLaunchTemplate"], a)])
    error_message = "the launch role writes no results and changes no template"
  }
}

run "wildcards_are_known_gaps" {
  command = plan

  assert {
    condition     = jsonencode(sort([for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Sid if s.Resource == "*"])) == jsonencode(["DescribeTasks", "FollowCommands", "PriceTasks"])
    error_message = "only the documented gaps may use Resource = *"
  }
}

run "description_is_frozen" {
  command = plan

  assert {
    condition     = aws_iam_policy.this.description == "CI policy task/launch: launch the project's task instances from its launch template, run tasks on them, read their output and terminate them"
    error_message = "the policy description must never change: it forces replacement"
  }
}

run "fits_policy_size_limit" {
  command = plan

  assert {
    condition     = length(aws_iam_policy.this.policy) <= 6144
    error_message = "managed policies are limited to 6144 characters"
  }
}

run "rejects_no_instance_types" {
  command = plan

  variables {
    instance_types = []
  }

  expect_failures = [var.instance_types]
}

# Spot through RunInstances also authorizes a spot-instances-request resource.
# The request carries no tags; the instance it creates still must satisfy
# RunTaskInstances (template, type, tags).
run "requests_spot_instances" {
  command = plan

  assert {
    condition = jsonencode([for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunAsSpot"]) == jsonencode([{
      Sid      = "RunAsSpot"
      Effect   = "Allow"
      Action   = "ec2:RunInstances"
      Resource = "arn:aws:ec2:us-east-1:123456789012:spot-instances-request/*"
    }])
    error_message = "the role may request spot only as part of a task launch"
  }
}

# The CLI caps the spot price at a fraction of the on-demand price (Pricing
# API), logs the current spot price and orders zones by placement score.
run "reads_prices_and_placement_scores" {
  command = plan

  assert {
    condition = jsonencode([for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "PriceTasks"]) == jsonencode([{
      Sid      = "PriceTasks"
      Effect   = "Allow"
      Action   = ["ec2:DescribeSpotPriceHistory", "ec2:GetSpotPlacementScores", "pricing:GetProducts"]
      Resource = "*"
    }])
    error_message = "price and placement reads are read-only gaps"
  }
}

# Without max_hours, the lifetime tag is still required, with any value.
run "requires_the_lifetime_tag" {
  command = plan

  assert {
    condition = (
      [for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Condition.StringLike["aws:RequestTag/MaxLifetimeHours"] == "?*" &&
      !contains(keys([for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Condition.StringEquals), "aws:RequestTag/MaxLifetimeHours")
    )
    error_message = "a launch without a MaxLifetimeHours tag must be refused"
  }
}

# With max_hours, the tag's value must be a whole number of hours up to it.
run "bounds_the_lifetime_tag" {
  command = plan

  variables {
    max_hours = 6
  }

  assert {
    condition = (
      jsonencode([for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Condition.StringEquals["aws:RequestTag/MaxLifetimeHours"]) == jsonencode(["1", "2", "3", "4", "5", "6"]) &&
      !contains(keys([for s in jsondecode(aws_iam_policy.this.policy).Statement : s if s.Sid == "RunTaskInstances"][0].Condition), "StringLike")
    )
    error_message = "MaxLifetimeHours must be one of 1..max_hours"
  }
}

run "rejects_a_fractional_max_hours" {
  command = plan

  variables {
    max_hours = 2.5
  }

  expect_failures = [var.max_hours]
}
