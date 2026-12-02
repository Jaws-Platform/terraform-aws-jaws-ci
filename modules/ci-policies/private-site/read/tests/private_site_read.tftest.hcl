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

# The whole document: every statement's Sid, actions, resources and condition,
# in order. A read added to an unscoped statement (an AdminGetUser on `*`
# would read the users of every pool) fails here.
run "statements" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_policy.this.policy).Statement == [
      {
        Sid    = "ReadTaggedDistributions"
        Effect = "Allow"
        Action = [
          "cloudfront:GetDistribution",
          "cloudfront:GetDistributionConfig",
          "cloudfront:ListTagsForResource",
        ]
        Resource  = ["arn:aws:cloudfront::123456789012:distribution/*"]
        Condition = { StringEquals = { "aws:ResourceTag/ManagedBy" = "JAWS" } }
      },
      {
        Sid    = "ReadCloudFrontConfiguration"
        Effect = "Allow"
        Action = [
          "cloudfront:GetOriginAccessControl",
          "cloudfront:GetResponseHeadersPolicy",
          "cloudfront:GetOriginRequestPolicy",
          "cloudfront:GetCachePolicy",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "ReadTaggedCertificates"
        Effect = "Allow"
        Action = [
          "acm:DescribeCertificate",
          "acm:ListTagsForCertificate",
        ]
        Resource  = ["arn:aws:acm:us-east-1:123456789012:certificate/*"]
        Condition = { StringEquals = { "aws:ResourceTag/ManagedBy" = "JAWS" } }
      },
      {
        Sid    = "ReadSignInFunctions"
        Effect = "Allow"
        Action = [
          "lambda:GetFunction",
          "lambda:GetFunctionConfiguration",
          "lambda:GetFunctionCodeSigningConfig",
          "lambda:ListVersionsByFunction",
          "lambda:ListTags",
        ]
        Resource = [
          "arn:aws:lambda:us-east-1:123456789012:function:acme-*-sign-in",
          "arn:aws:lambda:us-east-1:123456789012:function:acme-*-sign-in:*",
        ]
      },
      {
        Sid    = "ReadTaggedUserPools"
        Effect = "Allow"
        Action = [
          "cognito-idp:DescribeUserPool",
          "cognito-idp:GetUserPoolMfaConfig",
          "cognito-idp:ListTagsForResource",
          "cognito-idp:DescribeUserPoolClient",
          "cognito-idp:ListUserPoolClients",
          "cognito-idp:DescribeManagedLoginBranding",
          "cognito-idp:DescribeManagedLoginBrandingByClient",
          "cognito-idp:GetGroup",
          "cognito-idp:AdminGetUser",
          "cognito-idp:AdminListGroupsForUser",
        ]
        Resource  = ["arn:aws:cognito-idp:us-east-1:123456789012:userpool/*"]
        Condition = { StringEquals = { "aws:ResourceTag/ManagedBy" = "JAWS" } }
      },
      {
        Sid      = "ReadUserPoolDomains"
        Effect   = "Allow"
        Action   = ["cognito-idp:DescribeUserPoolDomain"]
        Resource = ["*"]
      },
    ]
    error_message = "private-site/read is exactly these six statements, each with its actions, resources and condition"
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
