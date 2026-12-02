mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
}

variables {
  name       = "acme-infra-ci-apply-private-site-manage"
  name_root  = "acme"
  managed_by = "JAWS"
}

# The ten statements, in order, and what each reaches. CreateTaggedDistributions
# is on `*`: CreateDistribution has no resource type, and CloudFront's guide
# says to name `*`, not `distribution/*`, for it.
run "sids_and_resources" {
  command = plan

  assert {
    condition = [for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Sid] == [
      "CreateTaggedDistributions",
      "ManageTaggedDistributions",
      "ManageCloudFrontConfiguration",
      "RequestTaggedCertificates",
      "ManageTaggedCertificates",
      "ManageSignInFunctions",
      "PassSignInRoles",
      "CreateTaggedUserPools",
      "ManageTaggedUserPools",
      "ManageUserPoolDomains",
    ]
    error_message = "private-site/manage has exactly the ten statements of the scoping table, in order"
  }

  assert {
    condition = {
      for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Sid => s.Resource
      } == {
      CreateTaggedDistributions     = ["*"]
      ManageTaggedDistributions     = ["arn:aws:cloudfront::123456789012:distribution/*"]
      ManageCloudFrontConfiguration = ["*"]
      RequestTaggedCertificates     = ["*"]
      ManageTaggedCertificates      = ["arn:aws:acm:us-east-1:123456789012:certificate/*"]
      ManageSignInFunctions = [
        "arn:aws:lambda:us-east-1:123456789012:function:acme-*-sign-in",
        "arn:aws:lambda:us-east-1:123456789012:function:acme-*-sign-in:*",
      ]
      PassSignInRoles       = ["arn:aws:iam::123456789012:role/acme-*-sign-in"]
      CreateTaggedUserPools = ["*"]
      ManageTaggedUserPools = ["arn:aws:cognito-idp:us-east-1:123456789012:userpool/*"]
      ManageUserPoolDomains = ["*"]
    }
    error_message = "each statement reaches only the resources of the scoping table"
  }
}

run "no_wildcard_actions" {
  command = plan

  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : [
        for a in flatten([s.Action]) : a != "*" && !endswith(a, ":*")
      ]
    ]))
    error_message = "no action may be `*` or `<service>:*`"
  }
}

run "pass_role_is_narrow" {
  command = plan

  assert {
    condition = length([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : s if contains(flatten([s.Action]), "iam:PassRole")
    ]) == 1
    error_message = "exactly one statement may hold iam:PassRole"
  }

  assert {
    condition = one([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : s if contains(flatten([s.Action]), "iam:PassRole")
      ]) == {
      Sid       = "PassSignInRoles"
      Effect    = "Allow"
      Action    = ["iam:PassRole"]
      Resource  = ["arn:aws:iam::123456789012:role/acme-*-sign-in"]
      Condition = { StringEquals = { "iam:PassedToService" = "lambda.amazonaws.com" } }
    }
    error_message = "iam:PassRole reaches only <name_root>-*-sign-in roles, passed to Lambda"
  }

  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : [
        for a in flatten([s.Action]) : !startswith(a, "iam:") || a == "iam:PassRole"
      ]
    ]))
    error_message = "no statement may hold an IAM action other than iam:PassRole"
  }
}

run "lambda_is_name_scoped" {
  command = plan

  assert {
    condition = length([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : s
      if anytrue([for a in flatten([s.Action]) : startswith(a, "lambda:")])
    ]) > 0
    error_message = "the policy must manage the sign-in functions"
  }

  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : [
        for r in flatten([s.Resource]) : can(regex("^arn:aws:lambda:us-east-1:123456789012:function:acme-\\*-sign-in(:\\*)?$", r))
      ] if anytrue([for a in flatten([s.Action]) : startswith(a, "lambda:")])
    ]))
    error_message = "every statement with a Lambda action reaches only the <name_root>-*-sign-in functions and their versions, in us-east-1"
  }

  # Lambda@Edge: CloudFront replicates the function only if the caller may.
  assert {
    condition = alltrue([
      for a in ["lambda:EnableReplication*", "lambda:DisableReplication*", "lambda:PublishVersion"] :
      contains(one([for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Action if s.Sid == "ManageSignInFunctions"]), a)
    ])
    error_message = "the sign-in functions statement holds replication and publishing"
  }
}

run "distributions_and_pools_are_tag_scoped" {
  command = plan

  assert {
    condition = alltrue([
      for sid in ["CreateTaggedDistributions", "RequestTaggedCertificates", "CreateTaggedUserPools"] :
      one([for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Condition.StringEquals["aws:RequestTag/ManagedBy"] if s.Sid == sid]) == "JAWS"
    ])
    error_message = "each create statement requires the request to tag ManagedBy = managed_by"
  }

  assert {
    condition = alltrue([
      for sid in ["ManageTaggedDistributions", "ManageTaggedCertificates", "ManageTaggedUserPools"] :
      one([for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Condition.StringEquals["aws:ResourceTag/ManagedBy"] if s.Sid == sid]) == "JAWS"
    ])
    error_message = "each manage statement requires the resource to carry ManagedBy = managed_by"
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Condition.StringEquals["acm:ValidationMethod"] if s.Sid == "RequestTaggedCertificates"]) == "DNS"
    error_message = "certificates are requested with DNS validation only"
  }
}

# A custom sign-in domain needs cloudfront:UpdateDistribution (Cognito's
# guide), on a distribution AWS owns. It is that one action and nothing else.
run "the_domain_statement_is_one_action" {
  command = plan

  assert {
    condition     = one([for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Action if s.Sid == "ManageUserPoolDomains"]) == ["cloudfront:UpdateDistribution"]
    error_message = "ManageUserPoolDomains holds only cloudfront:UpdateDistribution"
  }
}

# The pool holds every user's MFA and passkeys: nothing here deletes it or
# sets a user's password.
run "cannot_delete_the_pool_or_set_passwords" {
  command = plan

  assert {
    condition = !anytrue(flatten([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : [
        for a in flatten([s.Action]) : contains(["cognito-idp:DeleteUserPool", "cognito-idp:AdminSetUserPassword"], a)
      ]
    ]))
    error_message = "private-site/manage must not delete the user pool or set a user's password"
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
    condition     = aws_iam_policy.this.description == "CI policy private-site/manage: manage the platform's private sites, sign-in functions and user pool"
    error_message = "the policy description must never change: it forces replacement"
  }
}
