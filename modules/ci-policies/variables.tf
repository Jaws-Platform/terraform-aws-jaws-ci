variable "name_root" {
  description = "Prefix of every policy name, in kebab-case. Policies are named `<name_root>-<project>-ci-<role>-<family>-<name>`."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name_root))
    error_message = "name_root must be kebab-case: lowercase letters, digits and single hyphens."
  }
}

variable "project" {
  description = "Project in kebab-case, for example `guitar` or `infra`. Used in policy names and as the `Project` tag value static-site policies are scoped to."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.project))
    error_message = "project must be kebab-case: lowercase letters, digits and single hyphens."
  }
}

variable "role" {
  description = "The CI role the policies are for: `plan`, `preview`, `apply`, `release`, `task` or `sync`. It decides which policies may be requested."
  type        = string

  validation {
    condition     = contains(["plan", "preview", "apply", "release", "task", "sync"], var.role)
    error_message = "role must be one of: plan, preview, apply, release, task, sync."
  }
}

variable "oidc_provider_arn" {
  description = "ARN of the account's GitHub Actions OIDC provider, which `foundation/read` may read."
  type        = string
}

variable "policies" {
  description = "Policies to create, from the catalog: `tfstate/read`, `tfstate/write`, `static-site/read`, `static-site/deploy`, `static-site/previews`, `foundation/read`, `foundation/manage`, `ecr/pull`, `ecr-public/pull`, `ecr/push`, `container/read`, `container/manage`, `container/release`, `container/schedule`, `compute/read`, `compute/manage`, `task/read`, `task/manage`, `task/launch`, `task/records`, `dataset/read`, `dataset/manage`, `databricks/read`, `databricks/manage`, `monitoring/read`, `monitoring/node`, `monitoring/config`, `monitoring/functions`, `monitoring/backup`, `monitoring/off-hours-page`, `mirror/read`, `mirror/sync`, `private-site/deploy`, `private-site/read`, `private-site/manage`, `email/read`, `email/manage`. Each role accepts only some of them; see the README."
  type        = set(string)

  validation {
    condition     = length(var.policies) > 0
    error_message = "policies must name at least one policy."
  }

  validation {
    condition     = alltrue([for p in var.policies : contains(keys(local.catalog), p)])
    error_message = "unknown policy in policies: ${join(", ", [for p in var.policies : p if !contains(keys(local.catalog), p)])}. Supported policies: ${join(", ", sort(keys(local.catalog)))}."
  }

  validation {
    condition     = alltrue([for p in var.policies : contains(local.allowed_classes[var.role], local.catalog[p]) if contains(keys(local.catalog), p)])
    error_message = "ci-${var.role}-role does not accept ${join(", ", [for p in var.policies : "${p} (a ${local.catalog[p]} policy)" if contains(keys(local.catalog), p) && !contains(local.allowed_classes[var.role], lookup(local.catalog, p, ""))])}. It accepts only ${join(" and ", local.allowed_classes[var.role])} policies: ${join(", ", sort([for p, c in local.catalog : p if contains(local.allowed_classes[var.role], c)]))}."
  }

  validation {
    condition     = !anytrue([for p in var.policies : startswith(p, "tfstate/")]) || var.policy_inputs.tfstate != null
    error_message = "tfstate/* policies require policy_inputs.tfstate."
  }

  validation {
    condition     = !anytrue([for p in var.policies : startswith(p, "static-site/")]) || var.policy_inputs.static_site != null
    error_message = "static-site/* policies require policy_inputs.static_site."
  }

  validation {
    condition     = !anytrue([for p in var.policies : contains(["static-site/read", "static-site/deploy"], p)]) || try(var.policy_inputs.static_site.zone_id, null) != null
    error_message = "static-site/read and static-site/deploy require policy_inputs.static_site.zone_id."
  }

  validation {
    condition     = !contains(var.policies, "static-site/deploy") || try(var.policy_inputs.static_site.record_names, null) != null
    error_message = "static-site/deploy requires policy_inputs.static_site.record_names."
  }

  validation {
    condition     = !anytrue([for p in var.policies : startswith(p, "foundation/")]) || var.policy_inputs.foundation != null
    error_message = "foundation/* policies require policy_inputs.foundation."
  }

  validation {
    condition     = !contains(var.policies, "task/launch") || try(length(var.policy_inputs.task.instance_types) > 0, false)
    error_message = "task/launch requires policy_inputs.task.instance_types."
  }

  validation {
    condition     = !contains(var.policies, "task/records") || try(var.policy_inputs.task.records != null, false)
    error_message = "task/records requires policy_inputs.task.records = { bucket, prefix }."
  }

  validation {
    condition     = !anytrue([for p in var.policies : startswith(p, "dataset/")]) || try(length(var.policy_inputs.dataset.bucket_names) > 0, false)
    error_message = "dataset/* policies require policy_inputs.dataset.bucket_names."
  }

  validation {
    condition     = !anytrue([for p in var.policies : startswith(p, "databricks/")]) || var.policy_inputs.databricks != null
    error_message = "databricks/* policies require policy_inputs.databricks = { secret_parameter_arn, events_object_arn }."
  }

  validation {
    condition     = !anytrue([for p in var.policies : startswith(p, "ecr/")]) || var.policy_inputs.ecr != null
    error_message = "ecr/* policies require policy_inputs.ecr."
  }

  validation {
    condition = !anytrue([for p in var.policies : startswith(p, "ecr/")]) || (
      try((var.policy_inputs.ecr.repository_arn != null) != (var.policy_inputs.ecr.repository_arns != null), false) &&
      try(length(var.policy_inputs.ecr.repository_arns), 1) > 0
    )
    error_message = "ecr/* policies take policy_inputs.ecr as exactly one of repository_arn or a non-empty repository_arns."
  }

  validation {
    condition     = !anytrue([for p in var.policies : startswith(p, "monitoring/")]) || (try(var.policy_inputs.monitoring.zone_id, null) == null) == (try(var.policy_inputs.monitoring.domain, null) == null)
    error_message = "monitoring/* policies take policy_inputs.monitoring.zone_id and domain together (the node's record), or neither."
  }

  validation {
    condition     = !anytrue([for p in var.policies : startswith(p, "mirror/")]) || try(var.policy_inputs.mirror.bucket_name, null) != null
    error_message = "mirror/* policies require policy_inputs.mirror.bucket_name."
  }

  validation {
    condition     = !contains(var.policies, "private-site/deploy") || (try(var.policy_inputs.private_site.bucket_name, null) != null && try(var.policy_inputs.private_site.distribution_arn, null) != null)
    error_message = "private-site/deploy requires policy_inputs.private_site.bucket_name and distribution_arn."
  }

  validation {
    condition     = !anytrue([for p in var.policies : contains(["private-site/read", "private-site/manage"], p)]) || try(var.policy_inputs.private_site.managed_by, null) != null
    error_message = "private-site/read and private-site/manage require policy_inputs.private_site.managed_by."
  }

  validation {
    condition     = !contains(var.policies, "email/read") || try(var.policy_inputs.email.read_parameter_arn, null) != null
    error_message = "email/read requires policy_inputs.email.read_parameter_arn."
  }

  validation {
    condition     = !contains(var.policies, "email/manage") || try(var.policy_inputs.email.write_parameter_arn, null) != null
    error_message = "email/manage requires policy_inputs.email.write_parameter_arn."
  }

  validation {
    condition     = !contains(var.policies, "monitoring/off-hours-page") || (try(var.policy_inputs.monitoring.zone_id, null) != null && try(var.policy_inputs.monitoring.domain, null) != null)
    error_message = "monitoring/off-hours-page requires policy_inputs.monitoring.zone_id and domain (the node's hosted zone and domain, for its certificate)."
  }
}

variable "policy_inputs" {
  description = "Values the requested policies are built from, one optional section per policy family. `tfstate` takes `bucket_arn` and exactly one of `key` or `prefix`. `static_site` takes `bucket_arn`, plus `zone_id` for `read` and `deploy` and `record_names` for `deploy`. `foundation` takes `state_bucket_arn`, `hosted_zone_arn` and optionally `managed_bucket_patterns`, `attachable_policy_arns` and `service_linked_role_services` (the AWS services whose service-linked role the stack owns, for example `[\"spot.amazonaws.com\"]`). `ecr` takes exactly one of `repository_arn` (one repository) or `repository_arns` (a non-empty list; the first repository gets `ecr/pull` and the n-th from the second on gets `ecr/pull-<n>`, likewise `ecr/push-<n>`, each its own managed policy). `container` optionally takes `attachable_policy_arns` for `container/manage`; `task` takes `instance_types` and optionally `profiles` (default `[\"cpu\"]`) and `max_hours` (the highest `MaxLifetimeHours` tag value a launch may carry; without it, any value, but the tag is always required) for `task/launch`, and `records = { bucket, prefix }` for `task/records` (the bucket's name and the key prefix, without a leading or trailing slash, the records are written under); `dataset` takes `bucket_names` for the `dataset/*` policies; `databricks` takes `secret_parameter_arn` (the one SSM parameter holding the Databricks credential) and `events_object_arn` (`arn:aws:s3:::<audit bucket>/events/project=<project>/*`) for the `databricks/*` policies; `monitoring` optionally takes `zone_id` and `domain` together, the monitoring node's hosted zone and record, for `monitoring/read` and `monitoring/config`, and requires them for `monitoring/off-hours-page`; `mirror` takes `bucket_name`, the project's mirror bucket (`<name_root>-<project>-mirror`), for the `mirror/*` policies; `private_site` takes `bucket_name` (`<name_root>-<project>`) and `distribution_arn` for `private-site/deploy`, and `managed_by`, the `ManagedBy` tag value the platform stamps on everything it builds (for example `JAWS`), for `private-site/read` and `private-site/manage`; `email` takes `read_parameter_arn` for `email/read` and `write_parameter_arn` for `email/manage`, the ARNs of the SSM parameters `/<name_root>/email/credentials/read` and `.../write`; the `container/*` policies are otherwise built from `project` alone, and the `compute/*` and other `monitoring/*` policies entirely."
  type = object({
    tfstate = optional(object({
      bucket_arn = string
      key        = optional(string)
      prefix     = optional(string)
    }))
    static_site = optional(object({
      bucket_arn   = string
      zone_id      = optional(string)
      record_names = optional(list(string))
    }))
    foundation = optional(object({
      state_bucket_arn             = string
      hosted_zone_arn              = string
      managed_bucket_patterns      = optional(list(string))
      attachable_policy_arns       = optional(list(string))
      service_linked_role_services = optional(list(string))
    }))
    ecr = optional(object({
      repository_arn  = optional(string)
      repository_arns = optional(list(string))
    }))
    container = optional(object({
      attachable_policy_arns = optional(list(string))
    }))
    task = optional(object({
      instance_types = optional(list(string))
      profiles       = optional(list(string), ["cpu"])
      max_hours      = optional(number)
      records = optional(object({
        bucket = string
        prefix = string
      }))
    }))
    dataset = optional(object({
      bucket_names = list(string)
    }))
    databricks = optional(object({
      secret_parameter_arn = string
      events_object_arn    = string
    }))
    monitoring = optional(object({
      zone_id = optional(string)
      domain  = optional(string)
    }))
    mirror = optional(object({
      bucket_name = string
    }))
    private_site = optional(object({
      bucket_name      = optional(string)
      distribution_arn = optional(string)
      managed_by       = optional(string)
    }))
    email = optional(object({
      read_parameter_arn  = optional(string)
      write_parameter_arn = optional(string)
    }))
  })
  default = {}
}
