variable "name" {
  description = "Name of the managed policy, for example `acme-infra-ci-apply-private-site-manage`."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", var.name))
    error_message = "name must be a valid IAM policy name: 1-128 characters from `A-Z a-z 0-9 + = , . @ _ -`."
  }
}

variable "name_root" {
  description = "Prefix of resource names, in kebab-case. The sign-in functions and their execution roles must be named `<name_root>-*-sign-in`."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name_root))
    error_message = "name_root must be kebab-case: lowercase letters, digits and single hyphens."
  }
}

variable "managed_by" {
  description = "Value of the `ManagedBy` tag on every resource the platform builds, for example `JAWS`. Distributions, certificates and user pools are created only with it and changed only while they carry it, except `cloudfront:UpdateDistribution`, which Cognito's custom domain needs on every distribution. Every resource the platform builds carries it, so the policy reaches the platform's other distributions and certificates too, not only private sites'."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$", var.managed_by))
    error_message = "managed_by must be letters and digits in hyphen-separated words, for example `JAWS`: no spaces."
  }
}
