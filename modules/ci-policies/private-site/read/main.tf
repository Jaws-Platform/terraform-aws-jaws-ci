data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  # The plan role trusts pull requests, so its reads stop at what the platform
  # built: the resources that carry ManagedBy = managed_by.
  resource_tag = {
    StringEquals = {
      "aws:ResourceTag/ManagedBy" = var.managed_by
    }
  }

  # The reads private-site/manage's resources need to refresh, and nothing
  # else: the same resources, read-only.
  policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadTaggedDistributions"
        Effect = "Allow"
        Action = [
          "cloudfront:GetDistribution",
          "cloudfront:GetDistributionConfig",
          "cloudfront:ListTagsForResource",
        ]
        Resource  = ["arn:aws:cloudfront::${local.account_id}:distribution/*"]
        Condition = local.resource_tag
      },
      {
        # Gap: origin access controls, response headers, origin request and
        # cache policies take no tag and have random IDs. GetCachePolicy is
        # for the managed cache policies the distribution looks up by ID.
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
        Resource  = ["arn:aws:acm:us-east-1:${local.account_id}:certificate/*"]
        Condition = local.resource_tag
      },
      {
        # The sign-in functions, <name_root>-<project>-sign-in, and their
        # versions; no other <name_root>-* function. GetFunction is also what
        # CloudFront checks on the version it replicates, so the apply role
        # holds this policy too.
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
          "arn:aws:lambda:us-east-1:${local.account_id}:function:${var.name_root}-*-sign-in",
          "arn:aws:lambda:us-east-1:${local.account_id}:function:${var.name_root}-*-sign-in:*",
        ]
      },
      {
        # AdminGetUser and AdminListGroupsForUser are how the provider reads a
        # user and a membership: Cognito's administrative reads.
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
        Resource  = ["arn:aws:cognito-idp:us-east-1:${local.account_id}:userpool/*"]
        Condition = local.resource_tag
      },
      {
        # Gap: DescribeUserPoolDomain takes no resource ARN. It is looked up
        # by the domain's name and discloses its pool and alias target only.
        Sid      = "ReadUserPoolDomains"
        Effect   = "Allow"
        Action   = ["cognito-idp:DescribeUserPoolDomain"]
        Resource = ["*"]
      },
    ]
  }
}

resource "aws_iam_policy" "this" {
  # Frozen: `description` forces replacement of the policy, which detaches it
  # from every role mid-apply. Document what a policy grants in the README.
  name        = var.name
  description = "CI policy private-site/read: read the platform's private sites, sign-in functions and user pool"
  policy      = jsonencode(local.policy)

  tags = {
    Component = "ci"
  }
}
