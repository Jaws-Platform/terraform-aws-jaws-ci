locals {
  # Requested policy name -> its module instance. Keys come from var.policies,
  # so they are known at plan time even when the ARNs are not.
  created = merge(
    { for m in module.tfstate_read : "tfstate/read" => m },
    { for m in module.tfstate_write : "tfstate/write" => m },
    { for m in module.static_site_read : "static-site/read" => m },
    { for m in module.static_site_deploy : "static-site/deploy" => m },
    { for m in module.static_site_previews : "static-site/previews" => m },
    { for m in module.foundation_read : "foundation/read" => m },
    { for m in module.foundation_manage : "foundation/manage" => m },
    { for m in module.ecr_pull : "ecr/pull" => m },
    { for m in module.ecr_public_pull : "ecr-public/pull" => m },
    { for m in module.ecr_push : "ecr/push" => m },
    { for n, m in module.ecr_pull_extra : "ecr/pull-${n}" => m },
    { for n, m in module.ecr_push_extra : "ecr/push-${n}" => m },
    { for m in module.container_read : "container/read" => m },
    { for m in module.container_manage : "container/manage" => m },
    { for m in module.container_release : "container/release" => m },
    { for m in module.container_schedule : "container/schedule" => m },
    { for m in module.compute_read : "compute/read" => m },
    { for m in module.compute_manage : "compute/manage" => m },
    { for m in module.task_read : "task/read" => m },
    { for m in module.task_manage : "task/manage" => m },
    { for m in module.task_launch : "task/launch" => m },
    { for m in module.task_records : "task/records" => m },
    { for m in module.dataset_read : "dataset/read" => m },
    { for m in module.dataset_manage : "dataset/manage" => m },
    { for m in module.databricks_read : "databricks/read" => m },
    { for m in module.databricks_manage : "databricks/manage" => m },
    { for m in module.monitoring_read : "monitoring/read" => m },
    { for m in module.monitoring_node : "monitoring/node" => m },
    { for m in module.monitoring_config : "monitoring/config" => m },
    { for m in module.monitoring_functions : "monitoring/functions" => m },
    { for m in module.monitoring_backup : "monitoring/backup" => m },
    { for m in module.monitoring_off_hours_page : "monitoring/off-hours-page" => m },
    { for m in module.mirror_read : "mirror/read" => m },
    { for m in module.mirror_sync : "mirror/sync" => m },
    { for m in module.private_site_deploy : "private-site/deploy" => m },
    { for m in module.private_site_read : "private-site/read" => m },
    { for m in module.private_site_manage : "private-site/manage" => m },
    { for m in module.email_read : "email/read" => m },
    { for m in module.email_manage : "email/manage" => m },
  )
}

output "arns" {
  description = "Map of requested policy (for example `static-site/read`) to the ARN of the managed policy created for it."
  value       = { for p, m in local.created : p => m.arn }
}

output "names" {
  description = "Map of requested policy to the name of the managed policy created for it."
  value       = { for p, m in local.created : p => m.name }
}

output "documents" {
  description = "Map of requested policy to its policy document as a JSON string."
  value       = { for p, m in local.created : p => m.policy }
}
