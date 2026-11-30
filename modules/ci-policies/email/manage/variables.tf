variable "name" {
  description = "Name of the managed policy, for example `acme-email-ci-apply-email-manage`."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", var.name))
    error_message = "name must be a valid IAM policy name: 1-128 characters from `A-Z a-z 0-9 + = , . @ _ -`."
  }
}

variable "credential_parameter_arn" {
  description = "ARN of the one SSM SecureString parameter holding the email write credential, `arn:aws:ssm:us-east-1:<account>:parameter/<name_root>/email/credentials/write`. The policy may read and decrypt this parameter only."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:ssm:us-east-1:[0-9]{12}:parameter/[A-Za-z0-9_.-]+/email/credentials/write$", var.credential_parameter_arn))
    error_message = "credential_parameter_arn must be the ARN of the email write credential in us-east-1, with no wildcard, for example `arn:aws:ssm:us-east-1:123456789012:parameter/acme/email/credentials/write`; change credential_parameter_arn."
  }
}
