locals {
  bucket_arn = "arn:aws:s3:::${var.bucket_name}"

  # For `jaws mirror sync`, which only the project's main branch runs. The
  # three actions are the whole grant. It reads no object back. It holds no
  # s3:DeleteObjectVersion, so on a versioned bucket a delete only adds a
  # delete marker, and nothing here can erase history. It writes nothing of
  # the bucket's own: no configuration, no policy, no versioning.
  policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListMirrorBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = [local.bucket_arn]
      },
      {
        Sid      = "WriteMirrorObjects"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = ["${local.bucket_arn}/*"]
      },
    ]
  }
}

resource "aws_iam_policy" "this" {
  name        = var.name
  description = "CI policy mirror/sync: list the project's mirror bucket, and add, replace and remove its current objects"
  policy      = jsonencode(local.policy)

  tags = {
    Component = "ci"
  }
}
