data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  # The platform stamps ManagedBy = managed_by on everything it builds, through
  # its provider default_tags. Creates must carry it; changes need it already,
  # except cloudfront:UpdateDistribution, which Cognito's custom domain needs
  # on `*` (ManageUserPoolDomains). Because the tag is on everything the
  # platform builds, these statements also reach its other distributions and
  # certificates (static sites, previews, the off-hours page), not only the
  # private sites'.
  request_tag = {
    StringEquals = {
      "aws:RequestTag/ManagedBy" = var.managed_by
    }
  }

  resource_tag = {
    StringEquals = {
      "aws:ResourceTag/ManagedBy" = var.managed_by
    }
  }

  distribution_arn = "arn:aws:cloudfront::${local.account_id}:distribution/*"
  certificate_arn  = "arn:aws:acm:us-east-1:${local.account_id}:certificate/*"
  user_pool_arn    = "arn:aws:cognito-idp:us-east-1:${local.account_id}:userpool/*"

  # The edge functions, <name_root>-<project>-sign-in, and their published
  # versions (Lambda@Edge replicates a version, `<function>:<n>`). No other
  # <name_root>-* function is reached.
  function_arns = [
    "arn:aws:lambda:us-east-1:${local.account_id}:function:${var.name_root}-*-sign-in",
    "arn:aws:lambda:us-east-1:${local.account_id}:function:${var.name_root}-*-sign-in:*",
  ]

  # Write-only: pair it with private-site/read, which the apply role also
  # needs for refresh, for the provider's waits, and for the lambda:GetFunction
  # that CloudFront checks when it associates an edge function.
  #
  # Creating with tags also authorizes the service's tagging action
  # (cloudfront:TagResource, acm:AddTagsToCertificate, cognito-idp:TagResource).
  # IAM puts the request's tags in aws:ResourceTag for a request that creates a
  # resource, so the ManageTagged* statements cover that check.
  policy = {
    Version = "2012-10-17"
    Statement = [
      # --- CloudFront ----------------------------------------------------------
      {
        # CreateDistribution takes no resource ARN: CloudFront's guide says to
        # name `*` for it, not distribution/*. The request tag is the scope.
        Sid       = "CreateTaggedDistributions"
        Effect    = "Allow"
        Action    = ["cloudfront:CreateDistribution"]
        Resource  = ["*"]
        Condition = local.request_tag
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
        Resource  = [local.distribution_arn]
        Condition = local.resource_tag
      },
      {
        # Gap: origin access controls, response headers policies and origin
        # request policies take no tag and have random IDs, and their create
        # actions take no resource ARN. They can't be scoped to the platform.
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

      # --- ACM: the distributions' and the sign-in domain's certificates -------
      {
        # A request carries no resource ARN; the tag and DNS validation are
        # the scope.
        Sid      = "RequestTaggedCertificates"
        Effect   = "Allow"
        Action   = ["acm:RequestCertificate"]
        Resource = ["*"]
        Condition = {
          StringEquals = {
            "aws:RequestTag/ManagedBy" = var.managed_by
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
        Resource  = [local.certificate_arn]
        Condition = local.resource_tag
      },

      # --- Lambda@Edge: the sign-in functions, <name_root>-*-sign-in ------------
      {
        # EnableReplication* and DisableReplication* are how CloudFront's guide
        # names them, with the asterisk: CloudFront checks them on the version
        # it replicates when a distribution gains or loses the function.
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
        Resource = local.function_arns
      },
      {
        # Each function's execution role is named like the function,
        # <name_root>-<project>-sign-in. It goes to Lambda and nowhere else.
        Sid      = "PassSignInRoles"
        Effect   = "Allow"
        Action   = ["iam:PassRole"]
        Resource = ["arn:aws:iam::${local.account_id}:role/${var.name_root}-*-sign-in"]
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "lambda.amazonaws.com"
          }
        }
      },

      # --- Cognito: the platform's user pool ------------------------------------
      {
        # CreateUserPool takes no resource ARN; the request tag is the scope.
        Sid       = "CreateTaggedUserPools"
        Effect    = "Allow"
        Action    = ["cognito-idp:CreateUserPool"]
        Resource  = ["*"]
        Condition = local.request_tag
      },
      {
        # Every pool action, the domain's, the client's, the branding's, the
        # users' and the groups', is authorized against the pool. Nothing
        # deletes the pool or sets a user's password.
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
        Resource  = [local.user_pool_arn]
        Condition = local.resource_tag
      },
      {
        # Gap: a custom sign-in domain needs permission to update CloudFront
        # distributions (Cognito's guide, "Using your own domain for managed
        # login"). The distribution is Cognito's, in an account AWS owns, so
        # it can't be named or tagged: `*`, as the guide gives it.
        Sid      = "ManageUserPoolDomains"
        Effect   = "Allow"
        Action   = ["cloudfront:UpdateDistribution"]
        Resource = ["*"]
      },
    ]
  }
}

resource "aws_iam_policy" "this" {
  # Frozen: `description` forces replacement of the policy, which detaches it
  # from every role mid-apply. Document what a policy grants in the README.
  name        = var.name
  description = "CI policy private-site/manage: manage the platform's private sites, sign-in functions and user pool"
  policy      = jsonencode(local.policy)

  tags = {
    Component = "ci"
  }
}
