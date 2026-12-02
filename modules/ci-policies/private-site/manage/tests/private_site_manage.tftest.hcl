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

# The whole document: every statement's Sid, actions, resources and condition,
# in order. Any added action, widened resource or dropped condition fails
# here. CreateTaggedDistributions is on `*`: CreateDistribution has no
# resource type, and CloudFront's guide says to name `*`, not
# `distribution/*`, for it.
run "statements" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_policy.this.policy).Statement == [
      {
        Sid       = "CreateTaggedDistributions"
        Effect    = "Allow"
        Action    = ["cloudfront:CreateDistribution"]
        Resource  = ["*"]
        Condition = { StringEquals = { "aws:RequestTag/ManagedBy" = "JAWS" } }
      },
      {
        Sid    = "ManageTaggedDistributions"
        Effect = "Allow"
        Action = [
          "cloudfront:UpdateDistribution",
          "cloudfront:DeleteDistribution",
          "cloudfront:TagResource",
          "cloudfront:UntagResource",
        ]
        Resource  = ["arn:aws:cloudfront::123456789012:distribution/*"]
        Condition = { StringEquals = { "aws:ResourceTag/ManagedBy" = "JAWS" } }
      },
      {
        Sid    = "ManageCloudFrontConfiguration"
        Effect = "Allow"
        Action = [
          "cloudfront:CreateOriginAccessControl",
          "cloudfront:UpdateOriginAccessControl",
          "cloudfront:DeleteOriginAccessControl",
          "cloudfront:CreateResponseHeadersPolicy",
          "cloudfront:UpdateResponseHeadersPolicy",
          "cloudfront:DeleteResponseHeadersPolicy",
          "cloudfront:CreateOriginRequestPolicy",
          "cloudfront:UpdateOriginRequestPolicy",
          "cloudfront:DeleteOriginRequestPolicy",
        ]
        Resource = ["*"]
      },
      {
        Sid      = "RequestTaggedCertificates"
        Effect   = "Allow"
        Action   = ["acm:RequestCertificate"]
        Resource = ["*"]
        Condition = {
          StringEquals = {
            "aws:RequestTag/ManagedBy" = "JAWS"
            "acm:ValidationMethod"     = "DNS"
          }
        }
      },
      {
        Sid    = "ManageTaggedCertificates"
        Effect = "Allow"
        Action = [
          "acm:DeleteCertificate",
          "acm:AddTagsToCertificate",
          "acm:RemoveTagsFromCertificate",
        ]
        Resource  = ["arn:aws:acm:us-east-1:123456789012:certificate/*"]
        Condition = { StringEquals = { "aws:ResourceTag/ManagedBy" = "JAWS" } }
      },
      {
        Sid    = "ManageSignInFunctions"
        Effect = "Allow"
        Action = [
          "lambda:CreateFunction",
          "lambda:UpdateFunctionCode",
          "lambda:UpdateFunctionConfiguration",
          "lambda:PublishVersion",
          "lambda:DeleteFunction",
          "lambda:TagResource",
          "lambda:UntagResource",
          "lambda:EnableReplication*",
          "lambda:DisableReplication*",
        ]
        Resource = [
          "arn:aws:lambda:us-east-1:123456789012:function:acme-*-sign-in",
          "arn:aws:lambda:us-east-1:123456789012:function:acme-*-sign-in:*",
        ]
      },
      {
        Sid       = "PassSignInRoles"
        Effect    = "Allow"
        Action    = ["iam:PassRole"]
        Resource  = ["arn:aws:iam::123456789012:role/acme-*-sign-in"]
        Condition = { StringEquals = { "iam:PassedToService" = "lambda.amazonaws.com" } }
      },
      {
        Sid       = "CreateTaggedUserPools"
        Effect    = "Allow"
        Action    = ["cognito-idp:CreateUserPool"]
        Resource  = ["*"]
        Condition = { StringEquals = { "aws:RequestTag/ManagedBy" = "JAWS" } }
      },
      {
        Sid    = "ManageTaggedUserPools"
        Effect = "Allow"
        Action = [
          "cognito-idp:UpdateUserPool",
          "cognito-idp:SetUserPoolMfaConfig",
          "cognito-idp:TagResource",
          "cognito-idp:UntagResource",
          "cognito-idp:CreateUserPoolDomain",
          "cognito-idp:UpdateUserPoolDomain",
          "cognito-idp:DeleteUserPoolDomain",
          "cognito-idp:CreateUserPoolClient",
          "cognito-idp:UpdateUserPoolClient",
          "cognito-idp:DeleteUserPoolClient",
          "cognito-idp:CreateManagedLoginBranding",
          "cognito-idp:UpdateManagedLoginBranding",
          "cognito-idp:DeleteManagedLoginBranding",
          "cognito-idp:AdminCreateUser",
          "cognito-idp:AdminUpdateUserAttributes",
          "cognito-idp:AdminDeleteUserAttributes",
          "cognito-idp:AdminDeleteUser",
          "cognito-idp:CreateGroup",
          "cognito-idp:UpdateGroup",
          "cognito-idp:DeleteGroup",
          "cognito-idp:AdminAddUserToGroup",
          "cognito-idp:AdminRemoveUserFromGroup",
        ]
        Resource  = ["arn:aws:cognito-idp:us-east-1:123456789012:userpool/*"]
        Condition = { StringEquals = { "aws:ResourceTag/ManagedBy" = "JAWS" } }
      },
      {
        Sid      = "ManageUserPoolDomains"
        Effect   = "Allow"
        Action   = ["cloudfront:UpdateDistribution"]
        Resource = ["*"]
      },
    ]
    error_message = "private-site/manage is exactly the ten statements of the scoping table, each with its actions, resources and condition"
  }
}

# Lambda@Edge's replication actions carry an asterisk by AWS's own naming.
# They are the only actions with one.
run "only_the_replication_actions_have_an_asterisk" {
  command = plan

  assert {
    condition = sort([
      for a in flatten([for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Action]) : a if strcontains(a, "*")
    ]) == tolist(["lambda:DisableReplication*", "lambda:EnableReplication*"])
    error_message = "the only actions with `*` are lambda:EnableReplication* and lambda:DisableReplication*"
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
