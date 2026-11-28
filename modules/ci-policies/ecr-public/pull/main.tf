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
        # resource-level support, so it is limited to ECR Public by condition.
        Sid      = "GetEcrPublicServiceBearerToken"
        Effect   = "Allow"
        Action   = "sts:GetServiceBearerToken"
        Resource = "*"
        Condition = {
          StringEquals = {
            "sts:AWSServiceName" = "ecr-public.amazonaws.com"
          }
        }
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
