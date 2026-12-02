variable "name" {
  description = "IAM role name. Inline policies are named `<name>-<key>`."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.name))
    error_message = "name must be a valid IAM role name: 1-64 characters from `A-Z a-z 0-9 + = , . @ _ -`."
  }
}

variable "description" {
  description = "IAM role description, for example `terraform plan for owner/repo pull requests (read-only)`."
  type        = string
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

variable "owner_id" {
  description = "Numeric GitHub ID of the repository owner (`gh api users/<owner> --jq .id`). When set together with `repository_id`, the role trusts GitHub's immutable subject form `repo:<owner>@<owner_id>/<name>@<repository_id>:...` instead of the name form `repo:<owner>/<name>:...` (see `trust_name_subject`)."
  type        = string
  default     = null

  validation {
    condition     = var.owner_id == null || can(regex("^[0-9]+$", var.owner_id))
    error_message = "owner_id must be null or a numeric GitHub user/organization ID."
  }

  validation {
    condition     = (var.owner_id == null) == (var.repository_id == null)
    error_message = "owner_id and repository_id must be set together (or both left null)."
  }
}

variable "repository_id" {
  description = "Numeric GitHub ID of the repository (`gh api repos/<owner>/<repo> --jq .id`). When set together with `owner_id`, the role trusts GitHub's immutable subject form instead of the name form (see `trust_name_subject`)."
  type        = string
  default     = null

  validation {
    condition     = var.repository_id == null || can(regex("^[0-9]+$", var.repository_id))
    error_message = "repository_id must be null or a numeric GitHub repository ID."
  }
}

variable "trust_name_subject" {
  description = "Keep trusting GitHub's name subject form `repo:<owner>/<name>:...` for `repository` and its aliases when `owner_id` and `repository_id` are set, beside the immutable form. Set it only for a repository that still issues the name form (one created before 2026-07-15 that has not opted in to immutable subjects), and remove it once the repository has. A name can pass to another repository; an ID cannot. Without the IDs the name form is trusted regardless."
  type        = bool
  default     = false
  nullable    = false
}

variable "repository_alias_owner_ids" {
  description = "Numeric GitHub owner ID of an alias whose owner is a different account from `repository`'s, keyed by the alias, for example `{ \"new-org/example\" = \"123456789\" }`. A repository that is transferred to another account keeps its `repository_id` and gets a new owner, and GitHub's immutable subject form carries the owner's ID as well as its name, so the alias is trusted in that form only with the new owner's ID. An alias without an entry is trusted with `owner_id`, which is right for a rename. Only used when `owner_id` and `repository_id` are set."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for alias in keys(var.repository_alias_owner_ids) : contains(var.repository_aliases, alias)])
    error_message = "every key of repository_alias_owner_ids must be one of repository_aliases; add the alias there, or remove the key."
  }

  validation {
    condition     = alltrue([for id in values(var.repository_alias_owner_ids) : can(regex("^[0-9]+$", id))])
    error_message = "every value of repository_alias_owner_ids must be a numeric GitHub user or organization ID (`gh api users/<owner> --jq .id`)."
  }

  validation {
    condition     = length(var.repository_alias_owner_ids) == 0 || var.owner_id != null
    error_message = "repository_alias_owner_ids only affects the immutable subject form, which needs owner_id and repository_id; set them, or remove repository_alias_owner_ids."
  }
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

  # try() because Terraform 1.11 does not short-circuit `||`: a malformed
  # entry must fail its own validation, not error inside another.
  validation {
    condition     = try(alltrue([for a in var.additional_repositories : can(regex("^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?/[A-Za-z0-9._-]+$", a.repository))]), false)
    error_message = "every additional repository must be an `owner/repo` string (e.g. `acme/platform`)."
  }

  validation {
    condition = try(
      length(distinct(concat([var.repository], var.repository_aliases, [for a in var.additional_repositories : a.repository]))) == 1 + length(var.repository_aliases) + length(var.additional_repositories),
      false,
    )
    error_message = "additional_repositories must not repeat `repository`, an alias or each other."
  }

  validation {
    condition = try(alltrue([
      for a in var.additional_repositories :
      (a.owner_id == null || can(regex("^[0-9]+$", a.owner_id))) && (a.repository_id == null || can(regex("^[0-9]+$", a.repository_id)))
    ]), false)
    error_message = "owner_id and repository_id of an additional repository must be numeric GitHub IDs."
  }

  validation {
    condition     = try(alltrue([for a in var.additional_repositories : (a.owner_id == null) == (a.repository_id == null)]), false)
    error_message = "owner_id and repository_id of an additional repository must be set together (or both left null)."
  }
}

variable "oidc_provider_arn" {
  description = "ARN of the account's GitHub Actions OIDC provider (`token.actions.githubusercontent.com`)."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:oidc-provider/token\\.actions\\.githubusercontent\\.com$", var.oidc_provider_arn))
    error_message = "oidc_provider_arn must be `arn:aws:iam::<account-id>:oidc-provider/token.actions.githubusercontent.com`."
  }
}

variable "subjects" {
  description = "Subject suffixes the role trusts, appended to `repo:<repository>:` (and to the immutable prefix when the IDs are set). For example `[\"pull_request\"]`, `[\"environment:prod\"]` or `[\"ref:refs/tags/v*\"]`. Subjects containing `*` or `?` are matched with `StringLike`; the others with `StringEquals`."
  type        = list(string)

  validation {
    condition     = length(var.subjects) > 0
    error_message = "subjects must contain at least one suffix (e.g. `pull_request`)."
  }

  validation {
    condition     = alltrue([for s in var.subjects : length(s) > 0 && !startswith(s, ":")])
    error_message = "every subject must be a non-empty suffix without a leading colon (e.g. `environment:prod`, not `:environment:prod`)."
  }
}

variable "trust_statement_sid" {
  description = "Sid of the single trust-policy statement. Only the trust policy JSON changes with it; set it to the Sid an existing role already uses to adopt the role without a diff."
  type        = string
  default     = "GitHubOidc"

  validation {
    condition     = can(regex("^[A-Za-z0-9]+$", var.trust_statement_sid))
    error_message = "trust_statement_sid must be alphanumeric."
  }
}

variable "inline_policies" {
  description = "Inline policies to attach, keyed by suffix. Each value is an IAM policy document object (`{ Version = \"2012-10-17\", Statement = [...] }`) that becomes `aws_iam_role_policy.this[<key>]` named `<name>-<key>` with `policy = jsonencode(value)`."
  # `any`, not `map(any)`: map(any) forces every document to one shared type,
  # which rejects two policies whose statements have different shapes.
  type    = any
  default = {}

  validation {
    condition     = can(keys(var.inline_policies))
    error_message = "inline_policies must be a map of policy-name suffix to policy document object."
  }

  validation {
    condition     = alltrue([for k, p in var.inline_policies : can(regex("^[A-Za-z0-9+=,.@_-]+$", k))])
    error_message = "every inline_policies key must be a valid IAM policy-name fragment (`A-Z a-z 0-9 + = , . @ _ -`)."
  }

  validation {
    condition     = alltrue([for k, p in var.inline_policies : can(p.Statement)])
    error_message = "every inline_policies value must be a policy document object with a `Statement` attribute."
  }
}

variable "managed_policy_arns" {
  description = "ARNs of managed policies to attach. Each becomes `aws_iam_role_policy_attachment.this[<arn>]`."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.managed_policy_arns : can(regex("^arn:aws:iam::(aws|[0-9]{12}):policy/.+$", a))])
    error_message = "every managed_policy_arns entry must be an IAM policy ARN (`arn:aws:iam::aws:policy/...` or `arn:aws:iam::<account-id>:policy/...`)."
  }
}

variable "managed_policies" {
  description = "Managed policies to attach, keyed by a name that is known at plan time. Each becomes `aws_iam_role_policy_attachment.keyed[<key>]`. Unlike `managed_policy_arns`, the ARNs may be unknown until apply, so policies created in the same run can be attached."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k, a in var.managed_policies : length(k) > 0])
    error_message = "every managed_policies key must be non-empty."
  }

  validation {
    condition     = alltrue([for k, a in var.managed_policies : can(regex("^arn:aws:iam::(aws|[0-9]{12}):policy/.+$", a))])
    error_message = "every managed_policies value must be an IAM policy ARN (`arn:aws:iam::aws:policy/...` or `arn:aws:iam::<account-id>:policy/...`)."
  }
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds for the role."
  type        = number
  default     = 3600

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200 seconds."
  }
}

variable "name_tag" {
  description = "Value of the `Name` tag. Left `null`, the module sets no `Name` tag and `Component` is the only tag it adds."
  type        = string
  default     = null
}

variable "component" {
  description = "Value of the `Component` tag on the role."
  type        = string

  validation {
    condition     = length(var.component) > 0
    error_message = "component must not be empty."
  }
}
