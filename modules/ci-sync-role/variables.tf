variable "name_root" {
  description = "Prefix of the role and policy names, in kebab-case. The role is named `<name_root>-<project>-ci-sync`."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name_root))
    error_message = "name_root must be kebab-case: lowercase letters, digits and single hyphens."
  }
}

variable "project" {
  description = "Project in kebab-case, for example `handbook`. The role is named `<name_root>-<project>-ci-sync`, and `mirror/sync` is scoped to the project's mirror bucket, `<name_root>-<project>-mirror`."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.project))
    error_message = "project must be kebab-case: lowercase letters, digits and single hyphens (e.g. `my-site`)."
  }

  validation {
    condition     = length("${var.name_root}-${var.project}-ci-sync") <= 64
    error_message = "name_root and project are too long: `<name_root>-<project>-ci-sync` must fit IAM's 64-character role name limit."
  }
}

variable "repository" {
  description = "GitHub repository whose workflows may assume the role, as `owner/repo`."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?/[A-Za-z0-9._-]+$", var.repository))
    error_message = "repository must be an `owner/repo` string (e.g. `acme/guitar`)."
  }
}

variable "owner_id" {
  description = "Numeric GitHub ID of the repository owner (`gh api users/<owner> --jq .id`). When set together with `repository_id`, the role trusts GitHub's immutable subject form `repo:<owner>@<owner_id>/<name>@<repository_id>:...` instead of the name form (see `trust_name_subject`)."
  type        = string
  default     = null
}

variable "repository_id" {
  description = "Numeric GitHub ID of the repository (`gh api repos/<owner>/<repo> --jq .id`). When set together with `owner_id`, the role trusts GitHub's immutable subject form instead of the name form."
  type        = string
  default     = null
}

variable "trust_name_subject" {
  description = "Keep trusting GitHub's name subject form `repo:<owner>/<name>:...` for `repository` when `owner_id` and `repository_id` are set, beside the immutable form. Set it only for a repository that still issues the name form (one created before 2026-07-15 that has not opted in to immutable subjects), and remove it once the repository has. Without the IDs the name form is trusted regardless."
  type        = bool
  default     = false
  nullable    = false
}

variable "oidc_provider_arn" {
  description = "ARN of the account's GitHub Actions OIDC provider (`token.actions.githubusercontent.com`)."
  type        = string
}

variable "policies" {
  description = "Managed policies to create and attach, by catalog name. This role accepts only sync and common policies: `mirror/sync`, `private-site/deploy`, `ecr/pull`, `ecr-public/pull`."
  type        = set(string)

  # Mirrors the catalog's allow-list so the error names this module.
  validation {
    condition     = length(var.policies) > 0 && alltrue([for p in var.policies : contains(["mirror/sync", "private-site/deploy", "ecr/pull", "ecr-public/pull"], p)])
    error_message = "ci-sync-role accepts only sync and common policies: mirror/sync, private-site/deploy, ecr/pull, ecr-public/pull."
  }
}

variable "policy_inputs" {
  description = "Values the requested policies are built from, one optional section per policy family. `mirror/sync` needs `mirror = { bucket_name }`, the project's mirror bucket; `private-site/deploy` needs `private_site = { bucket_name, distribution_arn }`; `ecr/pull` needs `ecr = { repository_arn }` (or `ecr = { repository_arns }` for several repositories, one policy each). The `ci-policies` module checks the shape."
  # `any`: the catalog module owns the type, so adding a policy family does not
  # touch the role modules.
  type    = any
  default = {}
}

variable "branch" {
  description = "The one branch whose workflows may assume the role, by its name, for example `main`. The role trusts `ref:refs/heads/<branch>` exactly: a pattern is refused, since it would let other branches assume the role, and so is a full ref such as `refs/heads/main`."
  type        = string
  default     = "main"

  validation {
    condition     = can(regex("^[A-Za-z0-9._/-]+$", var.branch)) && !startswith(var.branch, "refs/")
    error_message = "branch must be one branch's name, such as `main`: letters, digits, `.`, `_`, `/` and `-`, with no `*` or `?` (a pattern would let other branches assume the role) and without a leading `refs/`."
  }
}
