locals {
  bucket_arn = "arn:aws:s3:::${var.bucket_name}"

  # For the project's main branch, which publishes the private site. It may
  # list and write the site under prod/ and invalidate its one distribution.
  # It can't read an object, delete a version, or change the distribution, the
  # function or any policy.
  #
  # The deploy command can't read the foundation's outputs, so it finds its
  # distribution by alias, the site's domain, with ListDistributions. That
  # action has no resource type: it lists every distribution's metadata in
  # the account (IDs, aliases, origins), never content. The invalidation stays
  # pinned to the one distribution's ARN, so a wrong lookup can't land it
  # anywhere else.
  policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListSiteBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = [local.bucket_arn]
        Condition = {
          StringLike = { "s3:prefix" = ["prod/*"] }
        }
      },
      {
        Sid      = "WriteSiteObjects"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = ["${local.bucket_arn}/prod/*"]
      },
      {
        Sid      = "FindSiteDistribution"
        Effect   = "Allow"
        Action   = ["cloudfront:ListDistributions"]
        Resource = ["*"]
      },
      {
        Sid      = "InvalidateSite"
        Effect   = "Allow"
        Action   = ["cloudfront:CreateInvalidation"]
        Resource = [var.distribution_arn]
      },
    ]
  }
}

resource "aws_iam_policy" "this" {
  name        = var.name
  description = "CI policy private-site/deploy: list and write the project's private site under prod/, and invalidate its distribution"
  policy      = jsonencode(local.policy)

  tags = {
    Component = "ci"
  }
}
