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

  mock_resource "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/mock"
    }
  }
}

variables {
  project           = "guitar"
  role              = "apply"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  policies          = ["tfstate/write", "static-site/read", "static-site/deploy"]

  policy_inputs = {
    tfstate = {
      bucket_arn = "arn:aws:s3:::acme-technologies-tfstate"
      prefix     = "project=guitar/"
    }
    static_site = {
      bucket_arn = "arn:aws:s3:::acme-technologies-guitar"
      zone_id    = "Z0123456789ABCDEFGHIJ"
      record_names = [
        "guitar.acme-corp.example",
        "dev.guitar.acme-corp.example",
        "*.preview.guitar.acme-corp.example",
      ]
    }
    foundation = {
      state_bucket_arn = "arn:aws:s3:::acme-technologies-tfstate"
      hosted_zone_arn  = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    }
    ecr = {
      repository_arn = "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-sites"
    }
    databricks = {
      secret_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/guitar/databricks"
      events_object_arn    = "arn:aws:s3:::acme-technologies-databricks-audit-logs/events/project=guitar/*"
    }
    monitoring = {
      zone_id = "Z0123456789ABCDEFGHIJ"
      domain  = "grafana.acme-corp.example"
    }
    mirror = {
      bucket_name = "acme-technologies-guitar-mirror"
    }
    email = {
      read_parameter_arn  = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/email/credentials/read"
      write_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/email/credentials/write"
    }
  }
  name_root = "acme-technologies"
}

run "creates_only_requested_policies" {
  command = plan

  assert {
    condition = (
      length(module.tfstate_read) == 0 &&
      length(module.tfstate_write) == 1 &&
      length(module.static_site_read) == 1 &&
      length(module.static_site_deploy) == 1 &&
      length(module.static_site_previews) == 0 &&
      length(module.foundation_read) == 0 &&
      length(module.foundation_manage) == 0 &&
      length(module.compute_read) == 0 &&
      length(module.compute_manage) == 0 &&
      length(module.monitoring_read) == 0 &&
      length(module.monitoring_node) == 0 &&
      length(module.monitoring_config) == 0 &&
      length(module.monitoring_functions) == 0 &&
      length(module.monitoring_backup) == 0 &&
      length(module.monitoring_off_hours_page) == 0
    )
    error_message = "exactly the requested policies must be created"
  }

  assert {
    condition     = jsonencode(sort(keys(output.arns))) == jsonencode(["static-site/deploy", "static-site/read", "tfstate/write"])
    error_message = "arns must be keyed by the requested policy names"
  }

  assert {
    condition = jsonencode(output.names) == jsonencode({
      "static-site/deploy" = "acme-technologies-guitar-ci-apply-static-site-deploy"
      "static-site/read"   = "acme-technologies-guitar-ci-apply-static-site-read"
      "tfstate/write"      = "acme-technologies-guitar-ci-apply-tfstate-write"
    })
    error_message = "policies must be named <name_root>-<project>-ci-<role>-<family>-<name>"
  }
}

run "every_policy_fits_the_managed_policy_size_limit" {
  command = plan

  variables {
    policies = [
      "tfstate/read",
      "tfstate/write",
      "static-site/read",
      "static-site/deploy",
      "foundation/read",
      "foundation/manage",
      "ecr/pull",
      "ecr/push",
      "container/read",
      "container/manage",
      "compute/read",
      "compute/manage",
      "databricks/read",
      "databricks/manage",
      "monitoring/read",
      "monitoring/node",
      "monitoring/config",
      "monitoring/functions",
      "monitoring/backup",
      "monitoring/off-hours-page",
      "mirror/read",
      "email/read",
      "email/manage",
    ]
  }

  # IAM counts managed policy size without whitespace; jsonencode emits none.
  assert {
    condition     = alltrue([for p, d in output.documents : length(d) <= 6144])
    error_message = "every policy document must fit IAM's 6,144-character managed policy limit"
  }

  assert {
    condition     = length(output.documents) == 23
    error_message = "every requested policy must produce a document"
  }

  # The monitoring documents are measured at their largest: with the record.
  assert {
    condition     = strcontains(output.documents["monitoring/read"], "route53:GetHostedZone") && strcontains(output.documents["monitoring/config"], "route53:ChangeResourceRecordSets")
    error_message = "the size run must include the monitoring record statements"
  }

  assert {
    condition     = strcontains(output.documents["monitoring/off-hours-page"], "ChangeTheValidationRecord") && strcontains(output.documents["monitoring/read"], "ReadTheOffHoursPage")
    error_message = "the size run must include the off-hours page statements"
  }
}

run "preview_role_accepts_previews" {
  command = plan

  variables {
    role     = "preview"
    policies = ["static-site/previews"]
  }

  assert {
    condition     = output.names["static-site/previews"] == "acme-technologies-guitar-ci-preview-static-site-previews"
    error_message = "the preview role must accept static-site/previews"
  }
}

run "plan_role_accepts_read_policies" {
  command = plan

  variables {
    role     = "plan"
    policies = ["tfstate/read", "static-site/read", "foundation/read"]
  }

  assert {
    condition     = length(output.arns) == 3
    error_message = "the plan role must accept every read policy"
  }
}

run "plan_role_rejects_write_policies" {
  command = plan

  variables {
    role     = "plan"
    policies = ["tfstate/read", "static-site/deploy"]
  }

  expect_failures = [var.policies]
}

run "plan_role_rejects_previews" {
  command = plan

  variables {
    role     = "plan"
    policies = ["static-site/previews"]
  }

  expect_failures = [var.policies]
}

run "preview_role_rejects_read_policies" {
  command = plan

  variables {
    role     = "preview"
    policies = ["static-site/previews", "tfstate/read"]
  }

  expect_failures = [var.policies]
}

run "apply_role_rejects_previews" {
  command = plan

  variables {
    policies = ["static-site/previews"]
  }

  expect_failures = [var.policies]
}

run "rejects_unknown_policy" {
  command = plan

  variables {
    policies = ["tfstate/read", "s3/everything"]
  }

  expect_failures = [var.policies]
}

run "rejects_empty_policies" {
  command = plan

  variables {
    policies = []
  }

  expect_failures = [var.policies]
}

run "rejects_tfstate_without_inputs" {
  command = plan

  variables {
    policies = ["tfstate/write"]
    policy_inputs = {
      foundation = {
        state_bucket_arn = "arn:aws:s3:::acme-technologies-tfstate"
        hosted_zone_arn  = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
      }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_static_site_without_inputs" {
  command = plan

  variables {
    role          = "preview"
    policies      = ["static-site/previews"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}

run "previews_need_only_the_bucket" {
  command = plan

  variables {
    role     = "preview"
    policies = ["static-site/previews"]
    policy_inputs = {
      static_site = { bucket_arn = "arn:aws:s3:::acme-technologies-guitar" }
    }
  }

  assert {
    condition     = length(module.static_site_previews) == 1
    error_message = "static-site/previews must not require zone_id or record_names"
  }
}

run "rejects_static_site_read_without_zone" {
  command = plan

  variables {
    role     = "plan"
    policies = ["static-site/read"]
    policy_inputs = {
      static_site = { bucket_arn = "arn:aws:s3:::acme-technologies-guitar" }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_static_site_deploy_without_record_names" {
  command = plan

  variables {
    policies = ["static-site/deploy"]
    policy_inputs = {
      static_site = {
        bucket_arn = "arn:aws:s3:::acme-technologies-guitar"
        zone_id    = "Z0123456789ABCDEFGHIJ"
      }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_foundation_without_inputs" {
  command = plan

  variables {
    policies      = ["foundation/manage"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}

run "rejects_role_outside_the_catalog" {
  command = plan

  variables {
    role = "deploy"
  }

  expect_failures = [var.role]
}

# --- common class: every role may pull the CI tool image ---------------------

run "every_role_accepts_ecr_pull" {
  command = plan

  variables {
    role     = "preview"
    policies = ["static-site/previews", "ecr/pull"]
  }

  assert {
    condition     = output.names["ecr/pull"] == "acme-technologies-guitar-ci-preview-ecr-pull"
    error_message = "the preview role must accept the common policy ecr/pull"
  }
}

run "plan_role_accepts_ecr_pull" {
  command = plan

  variables {
    role     = "plan"
    policies = ["tfstate/read", "ecr/pull"]
  }

  assert {
    condition     = length(output.arns) == 2
    error_message = "the plan role must accept the common policy ecr/pull"
  }
}

# ecr-public/pull is a common policy, so every role may take it. It needs no
# policy_inputs: neither action has resource-level support.
run "every_role_may_take_ecr_public_pull_plan" {
  command = plan

  variables {
    role          = "plan"
    policies      = ["ecr-public/pull"]
    policy_inputs = {}
  }

  assert {
    condition     = length(output.arns) == 1 && output.names["ecr-public/pull"] == "acme-technologies-guitar-ci-plan-ecr-public-pull"
    error_message = "the plan role must create one ecr-public/pull policy, named <name_root>-<project>-ci-plan-ecr-public-pull"
  }
}

run "every_role_may_take_ecr_public_pull_preview" {
  command = plan

  variables {
    role          = "preview"
    policies      = ["ecr-public/pull"]
    policy_inputs = {}
  }

  assert {
    condition     = length(output.arns) == 1 && output.names["ecr-public/pull"] == "acme-technologies-guitar-ci-preview-ecr-public-pull"
    error_message = "the preview role must create one ecr-public/pull policy, named <name_root>-<project>-ci-preview-ecr-public-pull"
  }
}

run "every_role_may_take_ecr_public_pull_apply" {
  command = plan

  variables {
    role          = "apply"
    policies      = ["ecr-public/pull"]
    policy_inputs = {}
  }

  assert {
    condition     = length(output.arns) == 1 && output.names["ecr-public/pull"] == "acme-technologies-guitar-ci-apply-ecr-public-pull"
    error_message = "the apply role must create one ecr-public/pull policy, named <name_root>-<project>-ci-apply-ecr-public-pull"
  }
}

run "every_role_may_take_ecr_public_pull_release" {
  command = plan

  variables {
    role          = "release"
    policies      = ["ecr-public/pull"]
    policy_inputs = {}
  }

  assert {
    condition     = length(output.arns) == 1 && output.names["ecr-public/pull"] == "acme-technologies-guitar-ci-release-ecr-public-pull"
    error_message = "the release role must create one ecr-public/pull policy, named <name_root>-<project>-ci-release-ecr-public-pull"
  }
}

run "every_role_may_take_ecr_public_pull_task" {
  command = plan

  variables {
    role          = "task"
    policies      = ["ecr-public/pull"]
    policy_inputs = {}
  }

  assert {
    condition     = length(output.arns) == 1 && output.names["ecr-public/pull"] == "acme-technologies-guitar-ci-task-ecr-public-pull"
    error_message = "the task role must create one ecr-public/pull policy, named <name_root>-<project>-ci-task-ecr-public-pull"
  }
}

run "apply_role_accepts_ecr_push" {
  command = plan

  variables {
    policies = ["foundation/manage", "ecr/push"]
  }

  assert {
    condition     = output.names["ecr/push"] == "acme-technologies-guitar-ci-apply-ecr-push"
    error_message = "the apply role must accept the write policy ecr/push"
  }
}

run "plan_role_rejects_ecr_push" {
  command = plan

  variables {
    role     = "plan"
    policies = ["ecr/push"]
  }

  expect_failures = [var.policies]
}

run "preview_role_rejects_ecr_push" {
  command = plan

  variables {
    role     = "preview"
    policies = ["ecr/push"]
  }

  expect_failures = [var.policies]
}

run "rejects_ecr_without_inputs" {
  command = plan

  variables {
    role          = "preview"
    policies      = ["ecr/pull"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}

# -- container/* and the release role ------------------------------------------

run "release_role_accepts_only_release_and_common" {
  command = plan

  variables {
    role     = "release"
    project  = "rusty-chess"
    policies = ["container/release", "ecr/pull"]
  }

  assert {
    condition     = jsonencode(sort(keys(output.names))) == jsonencode(["container/release", "ecr/pull"])
    error_message = "the release role must get exactly the requested policies"
  }

  assert {
    condition     = output.names["container/release"] == "acme-technologies-rusty-chess-ci-release-container-release"
    error_message = "release policies are named <name_root>-<project>-ci-release-<family>-<name>"
  }
}

run "release_role_rejects_write" {
  command = plan

  variables {
    role     = "release"
    policies = ["container/manage"]
  }

  expect_failures = [var.policies]
}

run "release_role_rejects_read" {
  command = plan

  variables {
    role     = "release"
    policies = ["container/read"]
  }

  expect_failures = [var.policies]
}

run "apply_role_accepts_container_manage" {
  command = plan

  variables {
    project  = "rusty-chess"
    policies = ["container/read", "container/manage"]
    policy_inputs = {
      container = {
        attachable_policy_arns = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]
      }
    }
  }

  assert {
    condition     = length(module.container_read) == 1 && length(module.container_manage) == 1 && length(module.container_release) == 0
    error_message = "the apply role gets container/read and container/manage"
  }

  assert {
    condition     = strcontains(output.documents["container/manage"], "CloudWatchAgentServerPolicy")
    error_message = "policy_inputs.container.attachable_policy_arns must reach container/manage"
  }
}

run "plan_role_accepts_container_read" {
  command = plan

  variables {
    role     = "plan"
    project  = "rusty-chess"
    policies = ["container/read"]
  }

  assert {
    condition     = output.names["container/read"] == "acme-technologies-rusty-chess-ci-plan-container-read"
    error_message = "the plan role gets container/read"
  }
}

run "apply_role_rejects_container_release" {
  command = plan

  variables {
    policies = ["container/release"]
  }

  expect_failures = [var.policies]
}


# -- compute/*: the network, instance role and log group part of container/* ----------

run "apply_role_accepts_compute_read_and_manage" {
  command = plan

  variables {
    project  = "tawe"
    policies = ["compute/read", "compute/manage"]
  }

  assert {
    condition = jsonencode(output.names) == jsonencode({
      "compute/manage" = "acme-technologies-tawe-ci-apply-compute-manage"
      "compute/read"   = "acme-technologies-tawe-ci-apply-compute-read"
    })
    error_message = "the apply role gets both compute policies"
  }

  assert {
    condition     = length(module.container_read) == 0 && length(module.container_manage) == 0
    error_message = "compute/* must not bring in container/*"
  }
}

run "plan_role_accepts_compute_read" {
  command = plan

  variables {
    role     = "plan"
    project  = "tawe"
    policies = ["compute/read"]
  }

  assert {
    condition     = output.names["compute/read"] == "acme-technologies-tawe-ci-plan-compute-read"
    error_message = "the plan role gets compute/read"
  }
}

run "plan_role_rejects_compute_manage" {
  command = plan

  variables {
    role     = "plan"
    project  = "tawe"
    policies = ["compute/manage"]
  }

  expect_failures = [var.policies]
}

run "task_role_rejects_compute_read" {
  command = plan

  variables {
    role     = "task"
    project  = "tawe"
    policies = ["compute/read"]
  }

  expect_failures = [var.policies]
}

run "task_role_rejects_compute_manage" {
  command = plan

  variables {
    role     = "task"
    project  = "tawe"
    policies = ["compute/manage"]
  }

  expect_failures = [var.policies]
}

# compute/* is a copy of part of container/*, so a project moves between them
# without its permissions changing. If container/* changes one of these
# statements, decide whether compute/* should change with it.
run "compute_read_statements_match_container_read" {
  command = plan

  variables {
    project  = "rusty-chess"
    policies = ["container/read", "compute/read"]
  }

  assert {
    condition = alltrue([
      for s in jsondecode(output.documents["compute/read"]).Statement :
      jsonencode(s) == jsonencode(one([for c in jsondecode(output.documents["container/read"]).Statement : c if c.Sid == s.Sid]))
    ])
    error_message = "every compute/read statement must equal the container/read statement with the same Sid"
  }
}

run "compute_manage_statements_match_container_manage" {
  command = plan

  variables {
    project  = "rusty-chess"
    policies = ["container/manage", "compute/manage"]
  }

  assert {
    condition = alltrue([
      for s in jsondecode(output.documents["compute/manage"]).Statement :
      jsonencode(s) == jsonencode(one([for c in jsondecode(output.documents["container/manage"]).Statement : c if c.Sid == s.Sid]))
      if s.Sid != "CreateTagsOnCreate"
    ])
    error_message = "every compute/manage statement but CreateTagsOnCreate must equal the container/manage statement with the same Sid"
  }

  # The one difference: compute/manage runs no instances, so it tags none.
  assert {
    condition = jsonencode(one([for s in jsondecode(output.documents["compute/manage"]).Statement : s.Condition.StringEquals["ec2:CreateAction"] if s.Sid == "CreateTagsOnCreate"])) == jsonencode([
      for a in one([for s in jsondecode(output.documents["container/manage"]).Statement : s.Condition.StringEquals["ec2:CreateAction"] if s.Sid == "CreateTagsOnCreate"]) : a if a != "RunInstances"
    ])
    error_message = "CreateTagsOnCreate must be the container/manage statement without RunInstances"
  }
}

run "dataset_manage_can_set_versioning_but_never_touches_objects" {
  command = plan

  variables {
    project  = "tawe"
    policies = ["dataset/manage"]
    policy_inputs = {
      dataset = { bucket_names = ["acme-technologies-tawe-nnue"] }
    }
  }

  assert {
    condition     = contains(flatten([for s in jsondecode(output.documents["dataset/manage"]).Statement : tolist(flatten([s.Action]))]), "s3:PutBucketVersioning")
    error_message = "the dataset-bucket module's versioning needs s3:PutBucketVersioning"
  }

  assert {
    condition     = !anytrue([for a in flatten([for s in jsondecode(output.documents["dataset/manage"]).Statement : tolist(flatten([s.Action]))]) : can(regex("^s3:.*Object", a))])
    error_message = "dataset/manage grants no object action"
  }
}

# -- task/* and the task role --------------------------------------------------------

run "task_role_accepts_only_task_and_common" {
  command = plan

  variables {
    role     = "task"
    project  = "rusty-chess"
    policies = ["task/launch"]
    policy_inputs = {
      task = { instance_types = ["c8a.xlarge"] }
    }
  }

  assert {
    condition     = output.names["task/launch"] == "acme-technologies-rusty-chess-ci-task-task-launch"
    error_message = "task policies are named <name_root>-<project>-ci-task-<family>-<name>"
  }

  assert {
    condition     = strcontains(output.documents["task/launch"], "c8a.xlarge")
    error_message = "policy_inputs.task.instance_types must reach task/launch"
  }
}

run "task_launch_bounds_the_lifetime_tag" {
  command = plan

  variables {
    role     = "task"
    project  = "rusty-chess"
    policies = ["task/launch"]
    policy_inputs = {
      task = { instance_types = ["c8a.xlarge"], max_hours = 3 }
    }
  }

  assert {
    condition = jsonencode(one([
      for s in jsondecode(output.documents["task/launch"]).Statement : s.Condition.StringEquals["aws:RequestTag/MaxLifetimeHours"] if s.Sid == "RunTaskInstances"
    ])) == jsonencode(["1", "2", "3"])
    error_message = "policy_inputs.task.max_hours must reach task/launch"
  }
}

run "task_launch_passes_only_the_profile_roles" {
  command = plan

  variables {
    role     = "task"
    project  = "rusty-chess"
    policies = ["task/launch"]
    policy_inputs = {
      task = { instance_types = ["c8a.xlarge", "g6.xlarge"], profiles = ["cpu", "gpu"] }
    }
  }

  assert {
    condition = one([
      for s in jsondecode(output.documents["task/launch"]).Statement : s.Resource if s.Sid == "PassTaskRole"
      ]) == [
      "arn:aws:iam::123456789012:role/acme-technologies-rusty-chess-task",
      "arn:aws:iam::123456789012:role/acme-technologies-rusty-chess-task-gpu",
    ]
    error_message = "the role passes the cpu profile's -task role and each other profile's -task-<profile> role, nothing else"
  }
}

run "task_launch_defaults_to_the_cpu_profile" {
  command = plan

  variables {
    role     = "task"
    project  = "rusty-chess"
    policies = ["task/launch"]
    policy_inputs = {
      task = { instance_types = ["c8a.xlarge"] }
    }
  }

  assert {
    condition = one([
      for s in jsondecode(output.documents["task/launch"]).Statement : s.Resource if s.Sid == "PassTaskRole"
    ]) == ["arn:aws:iam::123456789012:role/acme-technologies-rusty-chess-task"]
    error_message = "without profiles, only the -task role can be passed, as before"
  }
}

run "task_role_rejects_write" {
  command = plan

  variables {
    role     = "task"
    policies = ["container/manage"]
  }

  expect_failures = [var.policies]
}

run "task_launch_requires_instance_types" {
  command = plan

  variables {
    role     = "task"
    policies = ["task/launch"]
  }

  expect_failures = [var.policies]
}

run "apply_role_accepts_task_read_and_manage" {
  command = plan

  variables {
    project  = "rusty-chess"
    policies = ["task/read", "task/manage"]
  }

  assert {
    condition     = length(module.task_read) == 1 && length(module.task_manage) == 1 && length(module.task_launch) == 0
    error_message = "the apply role gets task/read and task/manage"
  }
}

run "apply_role_rejects_task_launch" {
  command = plan

  variables {
    policies      = ["task/launch"]
    policy_inputs = { task = { instance_types = ["c8a.xlarge"] } }
  }

  expect_failures = [var.policies]
}

run "task_role_accepts_task_records" {
  command = plan

  variables {
    role     = "task"
    project  = "rusty-chess"
    policies = ["task/launch", "task/records", "ecr/pull"]
    policy_inputs = {
      ecr = { repository_arn = "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-rusty-chess" }
      task = {
        instance_types = ["c8a.xlarge"]
        records = {
          bucket = "acme-technologies-billing-123456789012"
          prefix = "raw/provider=acme/source=task-runs/project=rusty-chess"
        }
      }
    }
  }

  assert {
    condition     = output.names["task/records"] == "acme-technologies-rusty-chess-ci-task-task-records"
    error_message = "task/records is named <name_root>-<project>-ci-task-task-records"
  }

  assert {
    condition     = one(jsondecode(output.documents["task/records"]).Statement).Resource == "arn:aws:s3:::acme-technologies-billing-123456789012/raw/provider=acme/source=task-runs/project=rusty-chess/*"
    error_message = "policy_inputs.task.records must reach task/records"
  }
}

# A role may write records without launching, so task/records does not need
# instance_types.
run "task_records_needs_only_its_records_section" {
  command = plan

  variables {
    role     = "task"
    policies = ["task/records"]
    policy_inputs = {
      task = {
        records = {
          bucket = "acme-technologies-billing-123456789012"
          prefix = "raw/provider=acme/source=task-runs/project=guitar"
        }
      }
    }
  }

  assert {
    condition     = length(module.task_records) == 1 && length(module.task_launch) == 0
    error_message = "task/records alone creates only task/records"
  }
}

run "task_records_requires_its_inputs" {
  command = plan

  variables {
    role     = "task"
    policies = ["task/records"]
  }

  expect_failures = [var.policies]
}

run "task_records_requires_records_beside_instance_types" {
  command = plan

  variables {
    role          = "task"
    policies      = ["task/records"]
    policy_inputs = { task = { instance_types = ["c8a.xlarge"] } }
  }

  expect_failures = [var.policies]
}

run "task_launch_still_requires_instance_types_beside_records" {
  command = plan

  variables {
    role     = "task"
    policies = ["task/launch"]
    policy_inputs = {
      task = {
        records = {
          bucket = "acme-technologies-billing-123456789012"
          prefix = "raw/provider=acme/source=task-runs/project=guitar"
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "plan_role_rejects_task_records" {
  command = plan

  variables {
    role     = "plan"
    policies = ["task/records"]
    policy_inputs = {
      task = {
        records = {
          bucket = "acme-technologies-billing-123456789012"
          prefix = "raw/provider=acme/source=task-runs/project=guitar"
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "apply_role_rejects_task_records" {
  command = plan

  variables {
    policies = ["task/records"]
    policy_inputs = {
      task = {
        records = {
          bucket = "acme-technologies-billing-123456789012"
          prefix = "raw/provider=acme/source=task-runs/project=guitar"
        }
      }
    }
  }

  expect_failures = [var.policies]
}

# The size run above uses the apply role, which accepts no task policy.
run "every_task_policy_fits_the_managed_policy_size_limit" {
  command = plan

  variables {
    role     = "task"
    policies = ["task/launch", "task/records", "ecr/pull"]
    policy_inputs = {
      ecr = { repository_arn = "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-guitar" }
      task = {
        instance_types = ["c8a.xlarge", "c8a.2xlarge", "g6.xlarge", "g6.2xlarge"]
        profiles       = ["cpu", "gpu"]
        records = {
          bucket = "acme-technologies-billing-123456789012"
          prefix = "raw/provider=acme/source=task-runs/project=guitar"
        }
      }
    }
  }

  assert {
    condition     = alltrue([for p, d in output.documents : length(d) <= 6144])
    error_message = "every task policy document must fit IAM's 6,144-character managed policy limit"
  }

  assert {
    condition     = length(output.documents) == 3
    error_message = "every requested task policy must produce a document"
  }
}

run "dataset_policies_by_class" {
  command = plan

  variables {
    project  = "rusty-chess"
    policies = ["dataset/read", "dataset/manage"]
    policy_inputs = {
      dataset = { bucket_names = ["acme-technologies-rusty-chess-nnue"] }
    }
  }

  assert {
    condition = jsonencode(output.names) == jsonencode({
      "dataset/manage" = "acme-technologies-rusty-chess-ci-apply-dataset-manage"
      "dataset/read"   = "acme-technologies-rusty-chess-ci-apply-dataset-read"
    })
    error_message = "the apply role gets both dataset policies"
  }

  assert {
    condition     = jsondecode(output.documents["dataset/manage"]).Statement[0].Resource == ["arn:aws:s3:::acme-technologies-rusty-chess-nnue"]
    error_message = "dataset policies are built from policy_inputs.dataset.bucket_names"
  }
}

run "plan_role_rejects_dataset_manage" {
  command = plan

  variables {
    role     = "plan"
    project  = "rusty-chess"
    policies = ["dataset/manage"]
    policy_inputs = {
      dataset = { bucket_names = ["acme-technologies-rusty-chess-nnue"] }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_dataset_without_inputs" {
  command = plan

  variables {
    role          = "plan"
    project       = "rusty-chess"
    policies      = ["dataset/read"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}

run "databricks_policies_by_class" {
  command = plan

  variables {
    project  = "databricks-poc"
    policies = ["databricks/read", "databricks/manage"]
    policy_inputs = {
      databricks = {
        secret_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/databricks-poc/databricks"
        events_object_arn    = "arn:aws:s3:::acme-technologies-databricks-audit-logs/events/project=databricks-poc/*"
      }
    }
  }

  assert {
    condition = jsonencode(output.names) == jsonencode({
      "databricks/manage" = "acme-technologies-databricks-poc-ci-apply-databricks-manage"
      "databricks/read"   = "acme-technologies-databricks-poc-ci-apply-databricks-read"
    })
    error_message = "the apply role gets both databricks policies"
  }

  assert {
    condition = alltrue([
      for p in ["databricks/read", "databricks/manage"] :
      one([for s in jsondecode(output.documents[p]).Statement : s.Resource if s.Sid == "ReadSecret"]) == "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/databricks-poc/databricks" &&
      one([for s in jsondecode(output.documents[p]).Statement : s.Resource if s.Sid == "AppendEvents"]) == "arn:aws:s3:::acme-technologies-databricks-audit-logs/events/project=databricks-poc/*"
    ])
    error_message = "databricks policies are built from policy_inputs.databricks"
  }

  assert {
    condition     = alltrue([for p, d in output.documents : length(d) < 6144])
    error_message = "every databricks policy fits the 6,144-character managed policy limit"
  }
}

run "plan_role_accepts_databricks_read" {
  command = plan

  variables {
    role     = "plan"
    project  = "databricks-poc"
    policies = ["tfstate/read", "compute/read", "databricks/read"]
    policy_inputs = {
      tfstate = {
        bucket_arn = "arn:aws:s3:::acme-technologies-tfstate"
        prefix     = "project=databricks-poc/"
      }
      databricks = {
        secret_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/databricks-poc/databricks"
        events_object_arn    = "arn:aws:s3:::acme-technologies-databricks-audit-logs/events/project=databricks-poc/*"
      }
    }
  }

  assert {
    condition     = output.names["databricks/read"] == "acme-technologies-databricks-poc-ci-plan-databricks-read"
    error_message = "the plan role gets databricks/read"
  }
}

run "plan_role_rejects_manage" {
  command = plan

  variables {
    role     = "plan"
    project  = "databricks-poc"
    policies = ["databricks/manage"]
    policy_inputs = {
      databricks = {
        secret_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/databricks-poc/databricks"
        events_object_arn    = "arn:aws:s3:::acme-technologies-databricks-audit-logs/events/project=databricks-poc/*"
      }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_databricks_without_inputs" {
  command = plan

  variables {
    role          = "plan"
    project       = "databricks-poc"
    policies      = ["databricks/read"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}

# databricks/manage adds no IAM: the apply role's compute/manage already
# manages every <name_root>-<project>-* role. Check that its role pattern
# matches both Databricks roles and holds every action their modules use.
run "compute_manage_covers_the_databricks_roles" {
  command = plan

  variables {
    project  = "databricks-poc"
    policies = ["compute/read", "compute/manage", "databricks/read", "databricks/manage"]
    policy_inputs = {
      databricks = {
        secret_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/databricks-poc/databricks"
        events_object_arn    = "arn:aws:s3:::acme-technologies-databricks-audit-logs/events/project=databricks-poc/*"
      }
    }
  }

  assert {
    condition = alltrue(flatten([
      for role in ["acme-technologies-databricks-poc-databricks-cross-account", "acme-technologies-databricks-poc-databricks-uc"] : [
        for a in ["iam:CreateRole", "iam:DeleteRole", "iam:TagRole", "iam:UntagRole", "iam:UpdateAssumeRolePolicy", "iam:PutRolePolicy", "iam:DeleteRolePolicy"] :
        anytrue([
          for s in jsondecode(output.documents["compute/manage"]).Statement :
          contains(tolist(flatten([s.Action])), a) && try(s.Condition, null) == null && anytrue([
            for r in tolist(flatten([s.Resource])) :
            can(regex("^${replace(replace(r, ".", "\\."), "*", ".*")}$", "arn:aws:iam::123456789012:role/${role}"))
          ])
        ])
      ]
    ]))
    error_message = "compute/manage must manage the -databricks-cross-account and -databricks-uc roles and their inline policies"
  }

  assert {
    condition = alltrue(flatten([
      for role in ["acme-technologies-databricks-poc-databricks-cross-account", "acme-technologies-databricks-poc-databricks-uc"] : [
        for a in ["iam:GetRole", "iam:GetRolePolicy", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole"] :
        anytrue([
          for s in jsondecode(output.documents["compute/read"]).Statement :
          contains(tolist(flatten([s.Action])), a) && anytrue([
            for r in tolist(flatten([s.Resource])) :
            can(regex("^${replace(replace(r, ".", "\\."), "*", ".*")}$", "arn:aws:iam::123456789012:role/${role}"))
          ])
        ])
      ]
    ]))
    error_message = "compute/read must read the -databricks- roles for refresh and delete"
  }

  assert {
    condition     = !anytrue([for d in values(output.documents) : contains(flatten([for s in jsondecode(d).Statement : tolist(flatten([s.Action]))]), "iam:AttachRolePolicy")])
    error_message = "neither Databricks role attaches a managed policy; their policies are inline"
  }
}

# The NAT's security group, its rules and the routes to the NAT come from
# compute/manage, and every refresh describe from compute/read; databricks/*
# does not repeat them.
run "compute_covers_the_nat_network" {
  command = plan

  variables {
    project  = "databricks-poc"
    policies = ["compute/read", "compute/manage", "databricks/read", "databricks/manage"]
    policy_inputs = {
      databricks = {
        secret_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/databricks-poc/databricks"
        events_object_arn    = "arn:aws:s3:::acme-technologies-databricks-audit-logs/events/project=databricks-poc/*"
      }
    }
  }

  assert {
    condition = alltrue(flatten([
      for need in [
        { a = "ec2:CreateSecurityGroup", r = "security-group" },
        { a = "ec2:CreateSecurityGroup", r = "vpc" },
        { a = "ec2:AuthorizeSecurityGroupIngress", r = "security-group" },
        { a = "ec2:AuthorizeSecurityGroupEgress", r = "security-group" },
        { a = "ec2:RevokeSecurityGroupEgress", r = "security-group" },
        { a = "ec2:DeleteSecurityGroup", r = "security-group" },
        { a = "ec2:CreateRoute", r = "route-table" },
        { a = "ec2:DeleteRoute", r = "route-table" },
        ] : anytrue([
          for s in jsondecode(output.documents["compute/manage"]).Statement :
          contains(tolist(flatten([s.Action])), need.a) && contains(tolist(flatten([s.Resource])), "arn:aws:ec2:us-east-1:123456789012:${need.r}/*")
      ])
    ]))
    error_message = "compute/manage must create, change and delete the NAT's security group and the routes to the NAT"
  }

  assert {
    condition = anytrue([
      for s in jsondecode(output.documents["compute/manage"]).Statement :
      contains(tolist(flatten([s.Action])), "ec2:CreateTags") && try(contains(s.Condition.StringEquals["ec2:CreateAction"], "CreateSecurityGroup"), false)
    ])
    error_message = "compute/manage tags the security group on create"
  }

  assert {
    condition = anytrue([
      for s in jsondecode(output.documents["compute/read"]).Statement : s.Action == "ec2:Describe*" && s.Resource == "*"
    ])
    error_message = "compute/read's ec2:Describe* covers every refresh describe of the NAT, its volume, group, routes and the endpoint"
  }
}

# Ruling R15: the provider tags the NAT root volume a second time after launch
# (no ec2:CreateAction). The volume already carries Project from the launch,
# so compute/manage's ManageProjectTags must allow that call for every key the
# Databricks stack's default_tags and nat-instance set.
run "compute_manage_tags_the_nat_root_volume" {
  command = plan

  variables {
    project  = "databricks-poc"
    policies = ["compute/manage", "databricks/manage"]
    policy_inputs = {
      databricks = {
        secret_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/databricks-poc/databricks"
        events_object_arn    = "arn:aws:s3:::acme-technologies-databricks-audit-logs/events/project=databricks-poc/*"
      }
    }
  }

  assert {
    condition = anytrue([
      for s in jsondecode(output.documents["compute/manage"]).Statement :
      s.Effect == "Allow" &&
      contains(tolist(flatten([s.Action])), "ec2:CreateTags") &&
      anytrue([
        for r in tolist(flatten([s.Resource])) :
        can(regex("^${replace(replace(r, ".", "\\."), "*", ".*")}$", "arn:aws:ec2:us-east-1:123456789012:volume/vol-0123456789abcdef0"))
      ]) &&
      jsonencode(s.Condition) == jsonencode({ StringEquals = { "aws:ResourceTag/Project" = "databricks-poc" } })
    ])
    error_message = "compute/manage must allow ec2:CreateTags on volumes tagged Project = <project>, with only that condition (no tag-key restriction)"
  }

  # Nothing in compute/manage restricts tag keys, so all ten keys pass:
  # Organization, Project, Environment, Repository, ManagedBy, Owner,
  # CostCenter, Workspace, Component, Name.
  assert {
    condition     = !anytrue([for s in jsondecode(output.documents["compute/manage"]).Statement : strcontains(jsonencode(try(s.Condition, {})), "aws:TagKeys")])
    error_message = "compute/manage must not restrict tag keys"
  }

  assert {
    condition = !anytrue([
      for s in jsondecode(output.documents["databricks/manage"]).Statement :
      contains(tolist(flatten([s.Action])), "ec2:CreateTags") && try(s.Condition.StringEquals["ec2:CreateAction"], null) == null && try(s.Condition.StringEquals["aws:ResourceTag/Project"], null) == null
    ])
    error_message = "databricks/manage must not tag volumes outside create calls without a ResourceTag condition"
  }
}

# The foundation stack owns the account's Spot service-linked role: the
# services listed reach both foundation policies, and they still fit IAM's limit.
run "foundation_policies_take_service_linked_role_services" {
  command = plan

  variables {
    policies = ["foundation/read", "foundation/manage"]
    policy_inputs = {
      foundation = {
        state_bucket_arn             = "arn:aws:s3:::acme-technologies-tfstate"
        hosted_zone_arn              = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
        service_linked_role_services = ["spot.amazonaws.com"]
      }
    }
  }

  assert {
    condition     = contains([for s in jsondecode(output.documents["foundation/read"]).Statement : s.Sid], "ReadServiceLinkedRoles")
    error_message = "foundation/read must read the listed services' service-linked roles"
  }

  assert {
    condition = alltrue([for sid in ["CreateServiceLinkedRoles", "ManageServiceLinkedRoles"] :
    contains([for s in jsondecode(output.documents["foundation/manage"]).Statement : s.Sid], sid)])
    error_message = "foundation/manage must create and tag the listed services' service-linked roles"
  }

  assert {
    condition     = alltrue([for p, d in output.documents : length(d) <= 6144])
    error_message = "the foundation policies must still fit IAM's 6,144-character managed policy limit"
  }
}

run "foundation_policies_omit_service_linked_roles_by_default" {
  command = plan

  variables {
    policies = ["foundation/read", "foundation/manage"]
  }

  assert {
    condition     = !anytrue([for p, d in output.documents : strcontains(d, "aws-service-role")])
    error_message = "without service_linked_role_services the foundation policies must not mention service-linked roles"
  }
}

# -- monitoring/*: the monitoring stack (billing normalizer and monitoring node) --

run "a_plan_role_takes_monitoring_read" {
  command = plan

  variables {
    role     = "plan"
    project  = "monitoring"
    policies = ["tfstate/read", "monitoring/read"]
  }

  assert {
    condition     = output.names["monitoring/read"] == "acme-technologies-monitoring-ci-plan-monitoring-read"
    error_message = "the plan role gets monitoring/read"
  }

  assert {
    condition     = one([for s in jsondecode(output.documents["monitoring/read"]).Statement : s.Resource if s.Sid == "ReadTheZone"]) == "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    error_message = "policy_inputs.monitoring.zone_id must reach monitoring/read"
  }
}

run "a_plan_role_rejects_the_monitoring_write_leaves" {
  command = plan

  variables {
    role     = "plan"
    project  = "monitoring"
    policies = ["monitoring/read", "monitoring/node", "monitoring/config", "monitoring/functions", "monitoring/backup", "monitoring/off-hours-page"]
  }

  expect_failures = [var.policies]
}

run "a_preview_role_rejects_monitoring_read" {
  command = plan

  variables {
    role     = "preview"
    project  = "monitoring"
    policies = ["monitoring/read"]
  }

  expect_failures = [var.policies]
}

run "an_apply_role_takes_every_monitoring_leaf" {
  command = plan

  variables {
    project  = "monitoring"
    policies = ["tfstate/write", "monitoring/read", "monitoring/node", "monitoring/config", "monitoring/functions", "monitoring/backup"]
  }

  assert {
    condition = jsonencode(output.names) == jsonencode({
      "monitoring/backup"    = "acme-technologies-monitoring-ci-apply-monitoring-backup"
      "monitoring/config"    = "acme-technologies-monitoring-ci-apply-monitoring-config"
      "monitoring/functions" = "acme-technologies-monitoring-ci-apply-monitoring-functions"
      "monitoring/node"      = "acme-technologies-monitoring-ci-apply-monitoring-node"
      "monitoring/read"      = "acme-technologies-monitoring-ci-apply-monitoring-read"
      "tfstate/write"        = "acme-technologies-monitoring-ci-apply-tfstate-write"
    })
    error_message = "the apply role gets every monitoring leaf, named <name_root>-<project>-ci-apply-monitoring-<leaf>"
  }

  assert {
    condition = jsonencode(one([for s in jsondecode(output.documents["monitoring/config"]).Statement : s if s.Sid == "ChangeTheNodeRecord"])) == jsonencode({
      Sid      = "ChangeTheNodeRecord"
      Effect   = "Allow"
      Action   = "route53:ChangeResourceRecordSets"
      Resource = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
      Condition = {
        "ForAllValues:StringEquals" = {
          "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["grafana.acme-corp.example"]
        }
      }
    })
    error_message = "policy_inputs.monitoring.zone_id and domain must reach monitoring/config"
  }

  assert {
    condition     = one([for s in jsondecode(output.documents["monitoring/node"]).Statement : s.Resource if s.Sid == "PassTheNodeRole"]) == "arn:aws:iam::123456789012:role/acme-technologies-monitoring"
    error_message = "the leaves are built from <name_root>-<project>"
  }
}

run "an_apply_role_takes_the_monitoring_off_hours_page" {
  command = plan

  variables {
    project  = "monitoring"
    policies = ["monitoring/read", "monitoring/off-hours-page"]
  }

  assert {
    condition     = output.names["monitoring/off-hours-page"] == "acme-technologies-monitoring-ci-apply-monitoring-off-hours-page"
    error_message = "named <name_root>-<project>-ci-apply-monitoring-off-hours-page"
  }

  assert {
    condition     = one([for s in jsondecode(output.documents["monitoring/off-hours-page"]).Statement : s.Resource if s.Sid == "ManageTheOffHoursFunction"]) == "arn:aws:cloudfront::123456789012:function/acme-technologies-monitoring-off-hours-page"
    error_message = "the function is <name_root>-<project>-off-hours-page"
  }

  assert {
    condition     = one([for s in jsondecode(output.documents["monitoring/off-hours-page"]).Statement : s.Condition["ForAllValues:StringEquals"]["acm:DomainNames"] if s.Sid == "RequestTheOffHoursCertificate"]) == ["grafana.acme-corp.example"]
    error_message = "policy_inputs.monitoring.domain must reach monitoring/off-hours-page"
  }

  assert {
    condition     = one([for s in jsondecode(output.documents["monitoring/off-hours-page"]).Statement : s.Resource if s.Sid == "ChangeTheValidationRecord"]) == "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    error_message = "policy_inputs.monitoring.zone_id must reach monitoring/off-hours-page"
  }
}

run "a_plan_role_rejects_the_monitoring_off_hours_page" {
  command = plan

  variables {
    role     = "plan"
    project  = "monitoring"
    policies = ["monitoring/read", "monitoring/off-hours-page"]
  }

  expect_failures = [var.policies]
}

run "rejects_the_monitoring_off_hours_page_without_a_zone_and_domain" {
  command = plan

  variables {
    project       = "monitoring"
    policies      = ["monitoring/read", "monitoring/off-hours-page"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}

run "rejects_the_monitoring_off_hours_page_without_a_domain" {
  command = plan

  variables {
    project  = "monitoring"
    policies = ["monitoring/off-hours-page"]
    policy_inputs = {
      monitoring = { zone_id = "Z0123456789ABCDEFGHIJ" }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_the_monitoring_off_hours_page_without_a_zone" {
  command = plan

  variables {
    project  = "monitoring"
    policies = ["monitoring/off-hours-page"]
    policy_inputs = {
      monitoring = { domain = "grafana.acme-corp.example" }
    }
  }

  expect_failures = [var.policies]
}

run "monitoring_without_a_record_needs_no_inputs" {
  command = plan

  variables {
    project       = "monitoring"
    policies      = ["monitoring/read", "monitoring/node", "monitoring/config", "monitoring/functions", "monitoring/backup"]
    policy_inputs = {}
  }

  assert {
    condition     = length(output.documents) == 5
    error_message = "the monitoring leaves need no policy_inputs"
  }

  assert {
    condition     = !anytrue([for d in values(output.documents) : strcontains(d, "route53:")])
    error_message = "without zone_id and domain no monitoring leaf reaches Route 53"
  }
}

run "rejects_a_monitoring_zone_without_a_domain" {
  command = plan

  variables {
    project  = "monitoring"
    policies = ["monitoring/read", "monitoring/config"]
    policy_inputs = {
      monitoring = { zone_id = "Z0123456789ABCDEFGHIJ" }
    }
  }

  expect_failures = [var.policies]
}

# --- ecr/*: one policy per repository ----------------------------------------

run "ecr_pull_of_one_repository" {
  command = plan

  variables {
    role     = "plan"
    policies = ["ecr/pull"]
    policy_inputs = {
      ecr = {
        repository_arn = "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-sites"
      }
    }
  }

  assert {
    condition     = keys(output.arns) == ["ecr/pull"]
    error_message = "a single repository must create exactly one ecr/pull policy"
  }

  assert {
    condition     = output.names["ecr/pull"] == "acme-technologies-guitar-ci-plan-ecr-pull"
    error_message = "a single repository must keep the policy name unchanged"
  }

  assert {
    condition     = jsondecode(output.documents["ecr/pull"]).Statement[1].Resource == "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-sites"
    error_message = "a single repository must be the resource of ecr/pull"
  }
}

run "a_list_of_one_repository_is_the_policy_of_repository_arn" {
  command = plan

  variables {
    role     = "plan"
    policies = ["ecr/pull"]
    policy_inputs = {
      ecr = {
        repository_arns = ["arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-sites"]
      }
    }
  }

  assert {
    condition     = output.documents == run.ecr_pull_of_one_repository.documents && output.names == run.ecr_pull_of_one_repository.names
    error_message = "repository_arns with one entry must produce the policy repository_arn produces"
  }
}

run "each_further_repository_gets_a_policy_of_its_own" {
  command = plan

  variables {
    role     = "plan"
    policies = ["ecr/pull"]
    policy_inputs = {
      ecr = {
        repository_arns = [
          "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-sites",
          "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-platform",
        ]
      }
    }
  }

  assert {
    condition     = keys(output.arns) == ["ecr/pull", "ecr/pull-2"]
    error_message = "the second repository must get ecr/pull-2"
  }

  assert {
    condition     = output.names["ecr/pull-2"] == "acme-technologies-guitar-ci-plan-ecr-pull-2"
    error_message = "the second policy must be named <ecr-pull name>-2"
  }

  assert {
    condition     = jsondecode(output.documents["ecr/pull"]).Statement[1].Resource == "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-sites"
    error_message = "ecr/pull must cover the first repository"
  }

  assert {
    condition     = jsondecode(output.documents["ecr/pull-2"]).Statement[1].Resource == "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-platform"
    error_message = "ecr/pull-2 must cover the second repository"
  }
}

run "push_takes_several_repositories_the_same_way" {
  command = plan

  variables {
    role     = "apply"
    policies = ["ecr/push"]
    policy_inputs = {
      ecr = {
        repository_arns = [
          "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-sites",
          "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-platform",
        ]
      }
    }
  }

  assert {
    condition     = keys(output.arns) == ["ecr/push", "ecr/push-2"]
    error_message = "the second repository must get ecr/push-2"
  }

  assert {
    condition     = jsondecode(output.documents["ecr/push-2"]).Statement[1].Resource == "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-platform"
    error_message = "ecr/push-2 must cover the second repository"
  }
}

run "rejects_ecr_with_both_forms" {
  command = plan

  variables {
    role     = "plan"
    policies = ["ecr/pull"]
    policy_inputs = {
      ecr = {
        repository_arn  = "arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-sites"
        repository_arns = ["arn:aws:ecr:us-east-1:123456789012:repository/acme-technologies-platform"]
      }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_an_empty_repository_list" {
  command = plan

  variables {
    role     = "plan"
    policies = ["ecr/pull"]
    policy_inputs = {
      ecr = {
        repository_arns = []
      }
    }
  }

  expect_failures = [var.policies]
}

# --- mirror: a pull request lists, and only a sync role writes ---------------

run "sync_role_accepts_only_sync_and_common" {
  command = plan

  variables {
    name_root = "acme"
    project   = "handbook"
    role      = "sync"
    policies  = ["mirror/sync", "ecr/pull"]
    policy_inputs = {
      mirror = { bucket_name = "acme-handbook-mirror" }
      ecr    = { repository_arn = "arn:aws:ecr:us-east-1:123456789012:repository/acme-platform" }
    }
  }

  assert {
    condition = jsonencode(output.names) == jsonencode({
      "ecr/pull"    = "acme-handbook-ci-sync-ecr-pull"
      "mirror/sync" = "acme-handbook-ci-sync-mirror-sync"
    })
    error_message = "the sync role takes mirror/sync and the common policies, named <name_root>-<project>-ci-sync-<family>-<name>"
  }

  assert {
    condition     = length(output.documents["mirror/sync"]) <= 6144
    error_message = "mirror/sync must fit IAM's 6,144-character managed policy limit"
  }
}

run "plan_role_accepts_mirror_read" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "handbook"
    role          = "plan"
    policies      = ["mirror/read"]
    policy_inputs = { mirror = { bucket_name = "acme-handbook-mirror" } }
  }

  assert {
    condition     = jsonencode(output.names) == jsonencode({ "mirror/read" = "acme-handbook-ci-plan-mirror-read" })
    error_message = "the plan role takes mirror/read, named <name_root>-<project>-ci-plan-mirror-read"
  }
}

run "plan_role_rejects_mirror_sync" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "handbook"
    role          = "plan"
    policies      = ["mirror/sync"]
    policy_inputs = { mirror = { bucket_name = "acme-handbook-mirror" } }
  }

  expect_failures = [var.policies]
}

run "apply_role_rejects_mirror_sync" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "handbook"
    role          = "apply"
    policies      = ["mirror/sync"]
    policy_inputs = { mirror = { bucket_name = "acme-handbook-mirror" } }
  }

  expect_failures = [var.policies]
}

run "sync_role_rejects_read_and_write" {
  command = plan

  variables {
    name_root = "acme"
    project   = "handbook"
    role      = "sync"
    policies  = ["mirror/read", "tfstate/write"]
    policy_inputs = {
      mirror  = { bucket_name = "acme-handbook-mirror" }
      tfstate = { bucket_arn = "arn:aws:s3:::acme-tfstate", prefix = "project=handbook/" }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_mirror_without_inputs" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "handbook"
    role          = "plan"
    policies      = ["mirror/read"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}

# --- private-site/deploy: only the sync role, and only with its inputs -------

run "sync_role_accepts_private_site_deploy" {
  command = plan

  variables {
    name_root = "acme"
    project   = "internal"
    role      = "sync"
    policies  = ["private-site/deploy"]
    policy_inputs = {
      private_site = {
        bucket_name      = "acme-internal"
        distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E1234567890ABC"
      }
    }
  }

  assert {
    condition     = jsonencode(output.names) == jsonencode({ "private-site/deploy" = "acme-internal-ci-sync-private-site-deploy" })
    error_message = "the sync role takes private-site/deploy"
  }
}

run "plan_role_rejects_private_site_deploy" {
  command = plan

  variables {
    name_root = "acme"
    project   = "internal"
    role      = "plan"
    policies  = ["private-site/deploy"]
    policy_inputs = {
      private_site = {
        bucket_name      = "acme-internal"
        distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E1234567890ABC"
      }
    }
  }

  expect_failures = [var.policies]
}

run "apply_role_rejects_private_site_deploy" {
  command = plan

  variables {
    name_root = "acme"
    project   = "internal"
    role      = "apply"
    policies  = ["private-site/deploy"]
    policy_inputs = {
      private_site = {
        bucket_name      = "acme-internal"
        distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E1234567890ABC"
      }
    }
  }

  expect_failures = [var.policies]
}

run "preview_role_rejects_private_site_deploy" {
  command = plan

  variables {
    name_root = "acme"
    project   = "internal"
    role      = "preview"
    policies  = ["private-site/deploy"]
    policy_inputs = {
      private_site = {
        bucket_name      = "acme-internal"
        distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E1234567890ABC"
      }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_private_site_deploy_without_a_distribution" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "internal"
    role          = "sync"
    policies      = ["private-site/deploy"]
    policy_inputs = { private_site = { bucket_name = "acme-internal" } }
  }

  expect_failures = [var.policies]
}

# --- private-site/read and manage: the platform's plan and apply roles -------

run "plan_role_accepts_private_site_read" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "infra"
    role          = "plan"
    policies      = ["private-site/read"]
    policy_inputs = { private_site = { managed_by = "JAWS" } }
  }

  assert {
    condition     = jsonencode(output.names) == jsonencode({ "private-site/read" = "acme-infra-ci-plan-private-site-read" })
    error_message = "the plan role takes private-site/read, named <name_root>-<project>-ci-plan-private-site-read"
  }

  assert {
    condition     = strcontains(output.documents["private-site/read"], "\"aws:ResourceTag/ManagedBy\":\"JAWS\"")
    error_message = "private-site/read is built from policy_inputs.private_site.managed_by"
  }
}

run "apply_role_accepts_private_site_read_and_manage" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "infra"
    role          = "apply"
    policies      = ["private-site/read", "private-site/manage"]
    policy_inputs = { private_site = { managed_by = "JAWS" } }
  }

  assert {
    condition = jsonencode(output.names) == jsonencode({
      "private-site/manage" = "acme-infra-ci-apply-private-site-manage"
      "private-site/read"   = "acme-infra-ci-apply-private-site-read"
    })
    error_message = "the apply role takes private-site/manage with private-site/read"
  }

  assert {
    condition     = strcontains(output.documents["private-site/manage"], "\"aws:RequestTag/ManagedBy\":\"JAWS\"") && strcontains(output.documents["private-site/manage"], "arn:aws:iam::123456789012:role/acme-*-sign-in")
    error_message = "private-site/manage is built from managed_by and name_root"
  }

  # IAM counts managed policy size without whitespace; jsonencode emits none.
  assert {
    condition     = alltrue([for p, d in output.documents : length(d) <= 6144])
    error_message = "private-site/read and private-site/manage must fit IAM's 6,144-character managed policy limit"
  }
}

run "plan_role_rejects_private_site_manage" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "infra"
    role          = "plan"
    policies      = ["private-site/manage"]
    policy_inputs = { private_site = { managed_by = "JAWS" } }
  }

  expect_failures = [var.policies]
}

run "preview_role_rejects_private_site_manage" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "infra"
    role          = "preview"
    policies      = ["private-site/manage"]
    policy_inputs = { private_site = { managed_by = "JAWS" } }
  }

  expect_failures = [var.policies]
}

run "sync_role_rejects_private_site_manage" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "internal"
    role          = "sync"
    policies      = ["private-site/manage"]
    policy_inputs = { private_site = { managed_by = "JAWS" } }
  }

  expect_failures = [var.policies]
}

run "rejects_private_site_read_without_managed_by" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "infra"
    role          = "plan"
    policies      = ["private-site/read"]
    policy_inputs = { private_site = { bucket_name = "acme-internal" } }
  }

  expect_failures = [var.policies]
}

run "rejects_private_site_manage_without_inputs" {
  command = plan

  variables {
    name_root     = "acme"
    project       = "infra"
    role          = "apply"
    policies      = ["private-site/manage"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}

run "every_role_may_take_ecr_public_pull_sync" {
  command = plan

  variables {
    role          = "sync"
    policies      = ["ecr-public/pull"]
    policy_inputs = {}
  }

  assert {
    condition     = length(output.arns) == 1 && output.names["ecr-public/pull"] == "acme-technologies-guitar-ci-sync-ecr-public-pull"
    error_message = "the sync role must create one ecr-public/pull policy, named <name_root>-<project>-ci-sync-ecr-public-pull"
  }
}

run "apply_role_gets_both_email_policies" {
  command = plan

  variables {
    policies = ["email/read", "email/manage"]
  }

  assert {
    condition = jsonencode(output.names) == jsonencode({
      "email/manage" = "acme-technologies-guitar-ci-apply-email-manage"
      "email/read"   = "acme-technologies-guitar-ci-apply-email-read"
    })
    error_message = "the apply role gets both email policies"
  }

  assert {
    condition = (
      one([for s in jsondecode(output.documents["email/read"]).Statement : s.Resource if s.Sid == "ReadEmailCredential"]) == "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/email/credentials/read" &&
      one([for s in jsondecode(output.documents["email/manage"]).Statement : s.Resource if s.Sid == "ReadEmailCredential"]) == "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/email/credentials/write"
    )
    error_message = "email/read is built from read_parameter_arn and email/manage from write_parameter_arn"
  }
}

run "plan_role_accepts_email_read" {
  command = plan

  variables {
    role     = "plan"
    policies = ["email/read"]
  }

  assert {
    condition     = output.names["email/read"] == "acme-technologies-guitar-ci-plan-email-read"
    error_message = "the plan role gets email/read"
  }
}

run "plan_role_rejects_email_manage" {
  command = plan

  variables {
    role     = "plan"
    policies = ["email/manage"]
  }

  expect_failures = [var.policies]
}

run "rejects_email_read_without_its_parameter" {
  command = plan

  variables {
    policies      = ["email/read"]
    policy_inputs = { email = { write_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/email/credentials/write" } }
  }

  expect_failures = [var.policies]
}

run "rejects_email_manage_without_its_parameter" {
  command = plan

  variables {
    policies      = ["email/manage"]
    policy_inputs = { email = { read_parameter_arn = "arn:aws:ssm:us-east-1:123456789012:parameter/acme-technologies/email/credentials/read" } }
  }

  expect_failures = [var.policies]
}

run "rejects_email_policies_without_inputs" {
  command = plan

  variables {
    policies      = ["email/manage"]
    policy_inputs = {}
  }

  expect_failures = [var.policies]
}
