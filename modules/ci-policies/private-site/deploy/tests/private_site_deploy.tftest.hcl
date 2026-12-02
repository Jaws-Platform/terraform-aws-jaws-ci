mock_provider "aws" {
  override_during = plan
}

variables {
  name             = "acme-internal-ci-sync-private-site-deploy"
  name_root        = "acme"
  project          = "internal"
  bucket_name      = "acme-internal"
  distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E1234567890ABC"
}

run "statements" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_policy.this.policy).Statement == [
      {
        Sid       = "ListSiteBucket"
        Effect    = "Allow"
        Action    = ["s3:ListBucket"]
        Resource  = ["arn:aws:s3:::acme-internal"]
        Condition = { StringLike = { "s3:prefix" = ["prod/*"] } }
      },
      {
        Sid      = "WriteSiteObjects"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = ["arn:aws:s3:::acme-internal/prod/*"]
      },
      {
        Sid      = "InvalidateSite"
        Effect   = "Allow"
        Action   = ["cloudfront:CreateInvalidation"]
        Resource = ["arn:aws:cloudfront::123456789012:distribution/E1234567890ABC"]
      },
    ]
    error_message = "the policy is exactly list under prod/, write under prod/, and invalidate the one distribution"
  }
}

run "rejects_another_bucket" {
  command = plan

  variables {
    bucket_name = "acme-other"
  }

  expect_failures = [var.bucket_name]
}

run "rejects_a_wildcard_distribution" {
  command = plan

  variables {
    distribution_arn = "arn:aws:cloudfront::123456789012:distribution/*"
  }

  expect_failures = [var.distribution_arn]
}
