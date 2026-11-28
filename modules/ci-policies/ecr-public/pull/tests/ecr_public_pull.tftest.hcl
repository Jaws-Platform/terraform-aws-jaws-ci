mock_provider "aws" {
  override_during = plan
}

variables {
  name = "acme-technologies-infra-ci-release-ecr-public-pull"
}

run "grants_ecr_public_login_alone" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_policy.this.policy).Statement == [
      {
        Sid      = "GetEcrPublicAuthorizationToken"
        Effect   = "Allow"
        Action   = "ecr-public:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid      = "GetEcrPublicServiceBearerToken"
        Effect   = "Allow"
        Action   = "sts:GetServiceBearerToken"
        Resource = "*"
        Condition = {
          StringEquals = {
            "sts:AWSServiceName" = "ecr-public.amazonaws.com"
          }
        }
      },
    ]
    error_message = "ecr-public/pull must only log in to ECR Public, and the bearer token only for ecr-public.amazonaws.com"
  }

  assert {
    condition     = aws_iam_policy.this.name == var.name && aws_iam_policy.this.tags == tomap({ Component = "ci" })
    error_message = "the policy must be named var.name and tagged Component = ci"
  }
}

# `description` forces replacement of the policy, which would detach it from
# every role mid-apply. It is frozen; change the README instead.
run "description_is_frozen" {
  command = plan

  assert {
    condition     = aws_iam_policy.this.description == "CI policy ecr-public/pull: log in to ECR Public to pull public images"
    error_message = "the policy description must never change: it forces replacement"
  }
}
