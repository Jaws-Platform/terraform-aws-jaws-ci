locals {
  bucket_arn = "arn:aws:s3:::${var.bucket_name}"

  # For the project's main branch, which publishes the private site. It may
  # list and write the site under prod/ and invalidate its one distribution.
  # It can't read an object, delete a version, or change the distribution, the
  # function or any policy.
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
