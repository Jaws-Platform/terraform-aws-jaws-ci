data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region

  policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadEmailCredential"
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = var.credential_parameter_arn
      },
      {
        # Parameter Store encrypts a SecureString with the parameter's ARN as
        # encryption context, so this decrypts that one parameter only.
        Sid      = "DecryptEmailCredentialThroughSsm"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "arn:aws:kms:${local.region}:${local.account_id}:key/*"
        Condition = {
          StringEquals = {
            "kms:EncryptionContext:PARAMETER_ARN" = var.credential_parameter_arn
            "kms:ViaService"                      = "ssm.us-east-1.amazonaws.com"
          }
        }
      },
    ]
  }
}

resource "aws_iam_policy" "this" {
  name        = var.name
  description = "CI policy email/manage: read the email write credential"
  policy      = jsonencode(local.policy)

  tags = {
    Component = "ci"
  }
}
