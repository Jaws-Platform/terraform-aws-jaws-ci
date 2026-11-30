locals {
  bucket_arn = "arn:aws:s3:::${var.bucket_name}"

  # For `jaws mirror plan`, which a pull request runs. A listing shows key
  # names, sizes and ETags, and never an object.
  policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListMirrorBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = [local.bucket_arn]
      },
    ]
  }
}

resource "aws_iam_policy" "this" {
  name        = var.name
  description = "CI policy mirror/read: list the project's mirror bucket"
  policy      = jsonencode(local.policy)

  tags = {
    Component = "ci"
  }
}
