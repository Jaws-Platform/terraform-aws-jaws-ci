variable "name_root" {
  description = "Prefix of the role and policy names, in kebab-case. The role is named `<name_root>-<project>-ci-apply`."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name_root))
    error_message = "name_root must be kebab-case: lowercase letters, digits and single hyphens."
  }
}

variable "project" {
  description = "Project in kebab-case, for example `guitar` or `infra`. The role is named `<name_root>-<project>-ci-apply`, and static-site policies are scoped to resources tagged `Project = <project>`."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.project))
    error_message = "project must be kebab-case: lowercase letters, digits and single hyphens (e.g. `my-site`)."
  }

  validation {
    condition     = length("${var.name_root}-${var.project}-ci-apply") <= 64
    error_message = "name_root and project are too long: `<name_root>-<project>-ci-apply` must fit IAM's 64-character role name limit."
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

variable "repository_aliases" {
  description = "Other names the same repository is trusted under, as `owner/repo`, for example its new name while it is being renamed. Each is trusted exactly like `repository`, with the same `repository_id` and, unless `repository_alias_owner_ids` gives it another, the same `owner_id`. Remove an alias once no workflow run can carry it."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.repository_aliases : can(regex("^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?/[A-Za-z0-9._-]+$", a))])
    error_message = "every repository alias must be an `owner/repo` string (e.g. `acme/guitar`)."
  }

  validation {
    condition     = !contains(var.repository_aliases, var.repository) && length(distinct(var.repository_aliases)) == length(var.repository_aliases)
    error_message = "repository_aliases must not repeat `repository` or each other."
  }
}

variable "repository_alias_owner_ids" {
  description = "Numeric GitHub owner ID of an alias whose owner is a different account from `repository`'s, keyed by the alias, for example `{ \"new-org/example\" = \"123456789\" }`: for a repository that is being transferred to another account, whose immutable subject then carries the new owner's ID. An alias without an entry is trusted with `owner_id`."
  type        = map(string)
  default     = {}
}

variable "additional_repositories" {
  description = "Other repositories whose workflows may assume the role, each trusted exactly like `repository` under its own IDs, for example the repository a platform's workflows are moving to. With both IDs, an entry is trusted in GitHub's immutable subject form only, unless its `trust_name_subject` keeps the name form beside it; without them, in the name form."
  type = list(object({
    repository         = string
    owner_id           = optional(string)
    repository_id      = optional(string)
    trust_name_subject = optional(bool, false)
  }))
  default = []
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
  description = "Keep trusting GitHub's name subject form `repo:<owner>/<name>:...` for `repository` and its aliases when `owner_id` and `repository_id` are set, beside the immutable form. Set it only for a repository that still issues the name form (one created before 2026-07-15 that has not opted in to immutable subjects), and remove it once the repository has. Without the IDs the name form is trusted regardless."
  type        = bool
  default     = false
  nullable    = false
}

variable "oidc_provider_arn" {
  description = "ARN of the account's GitHub Actions OIDC provider (`token.actions.githubusercontent.com`)."
  type        = string
}

variable "policies" {
  description = "Managed policies to create and attach, by catalog name. This role accepts only read, write and common policies: `tfstate/read`, `tfstate/write`, `static-site/read`, `static-site/deploy`, `foundation/read`, `foundation/manage`, `container/read`, `container/manage`, `container/schedule`, `compute/read`, `compute/manage`, `task/read`, `task/manage`, `dataset/read`, `dataset/manage`, `databricks/read`, `databricks/manage`, `monitoring/read`, `monitoring/node`, `monitoring/config`, `monitoring/functions`, `monitoring/backup`, `mirror/read`, `private-site/read`, `private-site/manage`, `email/read`, `email/manage`, `ecr/pull`, `ecr-public/pull`, `ecr/push`."
  type        = set(string)
}

variable "policy_inputs" {
  description = "Values the requested policies are built from, one optional section per policy family, for example `tfstate = { bucket_arn, key or prefix }`, `static_site = { bucket_arn, zone_id?, record_names? }` and `foundation = { state_bucket_arn, hosted_zone_arn }`. Only the sections the requested policies need are required. The `ci-policies` module documents every section and checks the shape."
  # `any`: the catalog module owns the type, so adding a policy family does not
  # touch the role modules.
  type    = any
  default = {}
}

variable "environment" {
  description = "GitHub environment whose jobs may assume the role. The role trusts `environment:<environment>`."
  type        = string
  default     = "prod"

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_-]*$", var.environment))
    error_message = "environment must be a GitHub environment name of letters, digits, `_` and `-`."
  }
}

variable "additional_environments" {
  description = "Other GitHub environments whose jobs may also assume the role, for example `[\"prod-rollout\"]` for a release's later jobs that run without a reviewer. Each adds `environment:<name>` in every subject form `environment` has. The trust statement's Sid stays `environment`'s. Restrict each one's deployment branches as tightly as `environment`'s."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for e in var.additional_environments : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]*$", e))])
    error_message = "every additional environment must be a GitHub environment name of letters, digits, `_` and `-`."
  }

  validation {
    condition     = !contains(var.additional_environments, var.environment) && length(distinct(var.additional_environments)) == length(var.additional_environments)
    error_message = "additional_environments must not repeat `environment` or each other."
  }
}
