mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
}

variables {
  name       = "acme-infra-ci-plan-private-site-read"
  name_root  = "acme"
  managed_by = "JAWS"
}

# Every action is a Get, List or Describe. Refreshing a user and a membership
# takes Cognito's two administrative reads, AdminGetUser and
# AdminListGroupsForUser, whose names start with `Admin`; they are the only
# exceptions, named here.
run "read_only" {
  command = plan

  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : [
        for a in flatten([s.Action]) :
        can(regex("^[a-z0-9-]+:(Get|List|Describe)", a)) || contains(["cognito-idp:AdminGetUser", "cognito-idp:AdminListGroupsForUser"], a)
      ]
    ]))
    error_message = "private-site/read must grant only Get, List and Describe actions, and Cognito's two administrative reads"
  }

  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : [
        for a in flatten([s.Action]) : a != "*" && !endswith(a, ":*") && !endswith(a, "*")
      ]
    ]))
    error_message = "no read action may be a wildcard"
  }
}

run "statements_and_resources" {
  command = plan

  assert {
    condition = {
      for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Sid => s.Resource
      } == {
      ReadTaggedDistributions     = ["arn:aws:cloudfront::123456789012:distribution/*"]
      ReadCloudFrontConfiguration = ["*"]
      ReadTaggedCertificates      = ["arn:aws:acm:us-east-1:123456789012:certificate/*"]
      ReadSignInFunctions = [
        "arn:aws:lambda:us-east-1:123456789012:function:acme-*-sign-in",
        "arn:aws:lambda:us-east-1:123456789012:function:acme-*-sign-in:*",
      ]
      ReadTaggedUserPools = ["arn:aws:cognito-idp:us-east-1:123456789012:userpool/*"]
      ReadUserPoolDomains = ["*"]
    }
    error_message = "the reads reach the same resources as private-site/manage"
  }
}

# The plan role trusts pull requests: it reads only the platform's own
# distributions, certificates and user pools, by their ManagedBy tag.
run "reads_are_tag_scoped" {
  command = plan

  assert {
    condition = alltrue([
      for sid in ["ReadTaggedDistributions", "ReadTaggedCertificates", "ReadTaggedUserPools"] :
      one([for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Condition.StringEquals["aws:ResourceTag/ManagedBy"] if s.Sid == sid]) == "JAWS"
    ])
    error_message = "distribution, certificate and user pool reads require ManagedBy = managed_by on the resource"
  }

  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : [
        for r in flatten([s.Resource]) : can(regex("^arn:aws:lambda:us-east-1:123456789012:function:acme-\\*-sign-in(:\\*)?$", r))
      ] if anytrue([for a in flatten([s.Action]) : startswith(a, "lambda:")])
    ]))
    error_message = "every Lambda read reaches only the <name_root>-*-sign-in functions and their versions, in us-east-1"
  }
}

run "rejects_a_bad_managed_by" {
  command = plan

  variables {
    managed_by = "jaws platform"
  }

  expect_failures = [var.managed_by]
}

# `description` forces replacement of the policy; it is frozen.
run "description_is_frozen" {
  command = plan

  assert {
    condition     = aws_iam_policy.this.description == "CI policy private-site/read: read the platform's private sites, sign-in functions and user pool"
    error_message = "the policy description must never change: it forces replacement"
  }
}
