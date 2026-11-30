mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }
}

variables {
  name                     = "acme-email-ci-apply-email-manage"
  credential_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme/email/credentials/write"
}

run "has_exactly_the_credential_statements" {
  command = plan

  assert {
    condition = jsonencode(jsondecode(aws_iam_policy.this.policy).Statement) == jsonencode([
      {
        Sid      = "ReadEmailCredential"
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = "arn:aws:ssm:us-east-1:123456789012:parameter/acme/email/credentials/write"
      },
      {
        Sid      = "DecryptEmailCredentialThroughSsm"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "arn:aws:kms:us-east-1:123456789012:key/*"
        Condition = {
          StringEquals = {
            "kms:EncryptionContext:PARAMETER_ARN" = "arn:aws:ssm:us-east-1:123456789012:parameter/acme/email/credentials/write"
            "kms:ViaService"                      = "ssm.us-east-1.amazonaws.com"
          }
        }
      },
    ])
    error_message = "email/manage reads and decrypts the one credential and does nothing else"
  }
}

run "rejects_the_other_credential" {
  command = plan

  variables {
    credential_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme/email/credentials/read"
  }

  expect_failures = [var.credential_parameter_arn]
}

run "rejects_a_wildcard" {
  command = plan

  variables {
    credential_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme/email/*"
  }

  expect_failures = [var.credential_parameter_arn]
}

run "rejects_a_wildcard_name" {
  command = plan

  variables {
    credential_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/*/email/credentials/write"
  }

  expect_failures = [var.credential_parameter_arn]
}

run "rejects_another_region" {
  command = plan

  variables {
    credential_parameter_arn = "arn:aws:ssm:eu-west-1:123456789012:parameter/acme/email/credentials/write"
  }

  expect_failures = [var.credential_parameter_arn]
}

# `description` forces replacement of the policy; it is frozen.
run "description_is_frozen" {
  command = plan

  assert {
    condition     = aws_iam_policy.this.description == "CI policy email/manage: read the email write credential"
    error_message = "the policy description must never change: it forces replacement"
  }
}

run "fits_policy_size_limit" {
  command = plan

  assert {
    condition     = length(aws_iam_policy.this.policy) < 6144
    error_message = "managed policies are limited to 6144 characters"
  }
}
