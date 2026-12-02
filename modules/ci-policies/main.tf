locals {
  # Every supported policy and its class. This is the only list of policy
  # names: a role's allow-list is the policies whose class it accepts. Adding
  # a policy means a folder under <family>/<name>, an entry here and a module
  # block below.
  catalog = {
    "tfstate/read"              = "read"
    "tfstate/write"             = "write"
    "static-site/read"          = "read"
    "static-site/deploy"        = "write"
    "static-site/previews"      = "preview"
    "foundation/read"           = "read"
    "foundation/manage"         = "write"
    "ecr/pull"                  = "common"
    "ecr-public/pull"           = "common"
    "ecr/push"                  = "write"
    "container/read"            = "read"
    "container/manage"          = "write"
    "container/release"         = "release"
    "container/schedule"        = "write"
    "compute/read"              = "read"
    "compute/manage"            = "write"
    "task/read"                 = "read"
    "task/manage"               = "write"
    "task/launch"               = "task"
    "task/records"              = "task"
    "dataset/read"              = "read"
    "dataset/manage"            = "write"
    "databricks/read"           = "read"
    "databricks/manage"         = "write"
    "monitoring/read"           = "read"
    "monitoring/node"           = "write"
    "monitoring/config"         = "write"
    "monitoring/functions"      = "write"
    "monitoring/backup"         = "write"
    "monitoring/off-hours-page" = "write"
    "mirror/read"               = "read"
    "mirror/sync"               = "sync"
    "private-site/deploy"       = "sync"
    "private-site/read"         = "read"
    "private-site/manage"       = "write"
    "email/read"                = "read"
    "email/manage"              = "write"
  }

  # plan and preview trust `pull_request`, so unreviewed code can assume them.
  # Only the apply role, behind a GitHub environment, may write. `common`
  # policies are ones every role needs to run at all, such as pulling the CI
  # tool image; they grant nothing a pull request could misuse.
  #
  # release trusts a consumer repository's release tags: it may ship an image
  # and roll it out (`container/release`), nothing that reads or changes the
  # stack.
  #
  # sync trusts one branch of a consumer repository, its main: it may list and
  # write that project's mirror bucket (`mirror/sync`) or deploy that project's
  # private site under `prod/` (`private-site/deploy`), and nothing else. No
  # other role accepts a sync policy, so no run of the pull_request event can
  # write a mirror or deploy a private site.
  allowed_classes = {
    plan    = ["read", "common"]
    preview = ["preview", "common"]
    apply   = ["read", "write", "common"]
    release = ["release", "common"]
    task    = ["task", "common"]
    sync    = ["sync", "common"]
  }

  # <name_root>-<project>-ci-<role>-<family>-<name>
  name_prefix = "${var.name_root}-${var.project}-ci-${var.role}"
  names       = { for p in keys(local.catalog) : p => "${local.name_prefix}-${replace(p, "/", "-")}" }

  tfstate     = var.policy_inputs.tfstate
  static_site = var.policy_inputs.static_site
  foundation  = var.policy_inputs.foundation
  ecr         = var.policy_inputs.ecr

  # Every repository the ecr/* policies cover, in order: the first keeps the
  # ecr/pull and ecr/push policies, each further one gets a policy of its own.
  ecr_repository_arns = (
    local.ecr == null ? [] :
    local.ecr.repository_arns != null ? local.ecr.repository_arns :
    local.ecr.repository_arn != null ? [local.ecr.repository_arn] : []
  )
  ecr_extra_repository_arns = { for i, arn in slice(local.ecr_repository_arns, min(1, length(local.ecr_repository_arns)), length(local.ecr_repository_arns)) : tostring(i + 2) => arn }
  container                 = var.policy_inputs.container
  task                      = var.policy_inputs.task
  dataset                   = var.policy_inputs.dataset
  databricks                = var.policy_inputs.databricks
  monitoring                = var.policy_inputs.monitoring
  mirror                    = var.policy_inputs.mirror
  private_site              = var.policy_inputs.private_site
  email                     = var.policy_inputs.email
}

module "tfstate_read" {
  source = "./tfstate/read"
  count  = contains(var.policies, "tfstate/read") ? 1 : 0

  name       = local.names["tfstate/read"]
  bucket_arn = local.tfstate.bucket_arn
  key        = local.tfstate.key
  prefix     = local.tfstate.prefix
}

module "tfstate_write" {
  source = "./tfstate/write"
  count  = contains(var.policies, "tfstate/write") ? 1 : 0

  name       = local.names["tfstate/write"]
  bucket_arn = local.tfstate.bucket_arn
  key        = local.tfstate.key
  prefix     = local.tfstate.prefix
}

module "static_site_read" {
  source = "./static-site/read"
  count  = contains(var.policies, "static-site/read") ? 1 : 0

  name       = local.names["static-site/read"]
  name_root  = var.name_root
  project    = var.project
  bucket_arn = local.static_site.bucket_arn
  zone_id    = local.static_site.zone_id
}

module "static_site_deploy" {
  source = "./static-site/deploy"
  count  = contains(var.policies, "static-site/deploy") ? 1 : 0

  name         = local.names["static-site/deploy"]
  name_root    = var.name_root
  project      = var.project
  bucket_arn   = local.static_site.bucket_arn
  zone_id      = local.static_site.zone_id
  record_names = local.static_site.record_names
}

module "static_site_previews" {
  source = "./static-site/previews"
  count  = contains(var.policies, "static-site/previews") ? 1 : 0

  name       = local.names["static-site/previews"]
  bucket_arn = local.static_site.bucket_arn
}

module "foundation_read" {
  source = "./foundation/read"
  count  = contains(var.policies, "foundation/read") ? 1 : 0

  name                    = local.names["foundation/read"]
  name_root               = var.name_root
  state_bucket_arn        = local.foundation.state_bucket_arn
  hosted_zone_arn         = local.foundation.hosted_zone_arn
  managed_bucket_patterns = local.foundation.managed_bucket_patterns
  oidc_provider_arn       = var.oidc_provider_arn

  service_linked_role_services = try(local.foundation.service_linked_role_services, null) == null ? [] : local.foundation.service_linked_role_services
}

module "foundation_manage" {
  source = "./foundation/manage"
  count  = contains(var.policies, "foundation/manage") ? 1 : 0

  name                    = local.names["foundation/manage"]
  name_root               = var.name_root
  state_bucket_arn        = local.foundation.state_bucket_arn
  hosted_zone_arn         = local.foundation.hosted_zone_arn
  managed_bucket_patterns = local.foundation.managed_bucket_patterns
  attachable_policy_arns  = local.foundation.attachable_policy_arns

  service_linked_role_services = try(local.foundation.service_linked_role_services, null) == null ? [] : local.foundation.service_linked_role_services
}

module "ecr_pull" {
  source = "./ecr/pull"
  count  = contains(var.policies, "ecr/pull") ? 1 : 0

  name           = local.names["ecr/pull"]
  repository_arn = local.ecr_repository_arns[0]
}

module "ecr_pull_extra" {
  source   = "./ecr/pull"
  for_each = contains(var.policies, "ecr/pull") ? local.ecr_extra_repository_arns : {}

  name           = "${local.names["ecr/pull"]}-${each.key}"
  repository_arn = each.value
}

module "ecr_public_pull" {
  source = "./ecr-public/pull"
  count  = contains(var.policies, "ecr-public/pull") ? 1 : 0

  name = local.names["ecr-public/pull"]
}

module "ecr_push" {
  source = "./ecr/push"
  count  = contains(var.policies, "ecr/push") ? 1 : 0

  name           = local.names["ecr/push"]
  repository_arn = local.ecr_repository_arns[0]
}

module "ecr_push_extra" {
  source   = "./ecr/push"
  for_each = contains(var.policies, "ecr/push") ? local.ecr_extra_repository_arns : {}

  name           = "${local.names["ecr/push"]}-${each.key}"
  repository_arn = each.value
}

module "container_read" {
  source = "./container/read"
  count  = contains(var.policies, "container/read") ? 1 : 0

  name      = local.names["container/read"]
  name_root = var.name_root
  project   = var.project
}

module "container_manage" {
  source = "./container/manage"
  count  = contains(var.policies, "container/manage") ? 1 : 0

  name                   = local.names["container/manage"]
  name_root              = var.name_root
  project                = var.project
  attachable_policy_arns = try(local.container.attachable_policy_arns, null) == null ? [] : local.container.attachable_policy_arns
}

module "container_release" {
  source = "./container/release"
  count  = contains(var.policies, "container/release") ? 1 : 0

  name      = local.names["container/release"]
  name_root = var.name_root
  project   = var.project
}

module "container_schedule" {
  source = "./container/schedule"
  count  = contains(var.policies, "container/schedule") ? 1 : 0

  name      = local.names["container/schedule"]
  name_root = var.name_root
  project   = var.project
}

module "compute_read" {
  source = "./compute/read"
  count  = contains(var.policies, "compute/read") ? 1 : 0

  name      = local.names["compute/read"]
  name_root = var.name_root
  project   = var.project
}

module "compute_manage" {
  source = "./compute/manage"
  count  = contains(var.policies, "compute/manage") ? 1 : 0

  name      = local.names["compute/manage"]
  name_root = var.name_root
  project   = var.project
}

module "task_read" {
  source = "./task/read"
  count  = contains(var.policies, "task/read") ? 1 : 0

  name      = local.names["task/read"]
  name_root = var.name_root
  project   = var.project
}

module "task_manage" {
  source = "./task/manage"
  count  = contains(var.policies, "task/manage") ? 1 : 0

  name      = local.names["task/manage"]
  name_root = var.name_root
  project   = var.project
}

module "task_launch" {
  source = "./task/launch"
  count  = contains(var.policies, "task/launch") ? 1 : 0

  name           = local.names["task/launch"]
  name_root      = var.name_root
  project        = var.project
  instance_types = try(local.task.instance_types, [])
  profiles       = try(local.task.profiles, ["cpu"])
  max_hours      = try(local.task.max_hours, null)
}

module "task_records" {
  source = "./task/records"
  count  = contains(var.policies, "task/records") ? 1 : 0

  name   = local.names["task/records"]
  bucket = local.task.records.bucket
  prefix = local.task.records.prefix
}

module "dataset_read" {
  source = "./dataset/read"
  count  = contains(var.policies, "dataset/read") ? 1 : 0

  name         = local.names["dataset/read"]
  name_root    = var.name_root
  project      = var.project
  bucket_names = local.dataset.bucket_names
}

module "dataset_manage" {
  source = "./dataset/manage"
  count  = contains(var.policies, "dataset/manage") ? 1 : 0

  name         = local.names["dataset/manage"]
  name_root    = var.name_root
  project      = var.project
  bucket_names = local.dataset.bucket_names
}

module "databricks_read" {
  source = "./databricks/read"
  count  = contains(var.policies, "databricks/read") ? 1 : 0

  name                 = local.names["databricks/read"]
  name_root            = var.name_root
  project              = var.project
  secret_parameter_arn = local.databricks.secret_parameter_arn
  events_object_arn    = local.databricks.events_object_arn
}

module "databricks_manage" {
  source = "./databricks/manage"
  count  = contains(var.policies, "databricks/manage") ? 1 : 0

  name                 = local.names["databricks/manage"]
  name_root            = var.name_root
  project              = var.project
  secret_parameter_arn = local.databricks.secret_parameter_arn
  events_object_arn    = local.databricks.events_object_arn
}

module "monitoring_read" {
  source = "./monitoring/read"
  count  = contains(var.policies, "monitoring/read") ? 1 : 0

  name      = local.names["monitoring/read"]
  name_root = var.name_root
  project   = var.project
  zone_id   = try(local.monitoring.zone_id, null)
}

module "monitoring_node" {
  source = "./monitoring/node"
  count  = contains(var.policies, "monitoring/node") ? 1 : 0

  name      = local.names["monitoring/node"]
  name_root = var.name_root
  project   = var.project
}

module "monitoring_config" {
  source = "./monitoring/config"
  count  = contains(var.policies, "monitoring/config") ? 1 : 0

  name      = local.names["monitoring/config"]
  name_root = var.name_root
  project   = var.project
  zone_id   = try(local.monitoring.zone_id, null)
  domain    = try(local.monitoring.domain, null)
}

module "monitoring_functions" {
  source = "./monitoring/functions"
  count  = contains(var.policies, "monitoring/functions") ? 1 : 0

  name      = local.names["monitoring/functions"]
  name_root = var.name_root
  project   = var.project
}

module "monitoring_backup" {
  source = "./monitoring/backup"
  count  = contains(var.policies, "monitoring/backup") ? 1 : 0

  name      = local.names["monitoring/backup"]
  name_root = var.name_root
  project   = var.project
}

module "monitoring_off_hours_page" {
  source = "./monitoring/off-hours-page"
  count  = contains(var.policies, "monitoring/off-hours-page") ? 1 : 0

  name      = local.names["monitoring/off-hours-page"]
  name_root = var.name_root
  project   = var.project
  zone_id   = local.monitoring.zone_id
  domain    = local.monitoring.domain
}

module "mirror_read" {
  source = "./mirror/read"
  count  = contains(var.policies, "mirror/read") ? 1 : 0

  name        = local.names["mirror/read"]
  name_root   = var.name_root
  project     = var.project
  bucket_name = local.mirror.bucket_name
}

module "mirror_sync" {
  source = "./mirror/sync"
  count  = contains(var.policies, "mirror/sync") ? 1 : 0

  name        = local.names["mirror/sync"]
  name_root   = var.name_root
  project     = var.project
  bucket_name = local.mirror.bucket_name
}

module "private_site_deploy" {
  source = "./private-site/deploy"
  count  = contains(var.policies, "private-site/deploy") ? 1 : 0

  name             = local.names["private-site/deploy"]
  name_root        = var.name_root
  project          = var.project
  bucket_name      = local.private_site.bucket_name
  distribution_arn = local.private_site.distribution_arn
}

module "private_site_read" {
  source = "./private-site/read"
  count  = contains(var.policies, "private-site/read") ? 1 : 0

  name       = local.names["private-site/read"]
  name_root  = var.name_root
  managed_by = local.private_site.managed_by
}

module "private_site_manage" {
  source = "./private-site/manage"
  count  = contains(var.policies, "private-site/manage") ? 1 : 0

  name       = local.names["private-site/manage"]
  name_root  = var.name_root
  managed_by = local.private_site.managed_by
}

module "email_read" {
  source = "./email/read"
  count  = contains(var.policies, "email/read") ? 1 : 0

  name                     = local.names["email/read"]
  credential_parameter_arn = local.email.read_parameter_arn
}

module "email_manage" {
  source = "./email/manage"
  count  = contains(var.policies, "email/manage") ? 1 : 0

  name                     = local.names["email/manage"]
  credential_parameter_arn = local.email.write_parameter_arn
}
