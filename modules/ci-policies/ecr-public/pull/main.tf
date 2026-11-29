locals {
  policy = {
    Version = "2012-10-17"
    Statement = [
      {
        # Docker login to public.ecr.aws. The action has no resource-level
        # support.
        Sid      = "GetEcrPublicAuthorizationToken"
        Effect   = "Allow"
        Action   = "ecr-public:GetAuthorizationToken"
        Resource = "*"
      },
      {
        # The login token is a service bearer token. The action has no
        # resource-level support, and ECR Public sets no condition key that
        # could limit it (sts:AWSServiceName never matches), so it is granted
        # as AWS's managed ECR Public policies grant it.
        Sid      = "GetEcrPublicServiceBearerToken"
        Effect   = "Allow"
        Action   = "sts:GetServiceBearerToken"
        Resource = "*"
      },
    ]
  }
}

resource "aws_iam_policy" "this" {
  name        = var.name
  description = "CI policy ecr-public/pull: log in to ECR Public to pull public images"
  policy      = jsonencode(local.policy)

  tags = {
    Component = "ci"
  }
}
