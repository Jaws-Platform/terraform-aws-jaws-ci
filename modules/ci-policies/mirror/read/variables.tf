variable "name" {
  description = "Name of the managed policy, for example `acme-handbook-ci-plan-mirror-read`."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", var.name))
    error_message = "name must be a valid IAM policy name: 1-128 characters from `A-Z a-z 0-9 + = , . @ _ -`."
  }
}

variable "name_root" {
  description = "Prefix of resource names, in kebab-case. The mirror bucket must be named `<name_root>-<project>-mirror`."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name_root))
    error_message = "name_root must be kebab-case: lowercase letters, digits and single hyphens."
  }
}

variable "project" {
  description = "Project name in kebab-case."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.project))
    error_message = "project must be kebab-case: lowercase letters, digits and single hyphens (e.g. `handbook`)."
  }
}

variable "bucket_name" {
  description = "The project's mirror bucket, named `<name_root>-<project>-mirror`."
  type        = string

  validation {
    condition     = var.bucket_name == "${var.name_root}-${var.project}-mirror"
    error_message = "bucket_name must be <name_root>-<project>-mirror, the project's mirror bucket."
  }
}
