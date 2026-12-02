mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/mock"
    }
  }

  mock_resource "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/mock"
    }
  }
}

variables {
  project           = "infra"
  repository        = "example-org/acme-technologies-infra"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  policies          = ["tfstate/write", "foundation/read", "foundation/manage"]

  policy_inputs = {
    tfstate = {
      bucket_arn = "arn:aws:s3:::acme-technologies-tfstate"
      key        = "project=infra/env=prod/infra-prod.tfstate"
    }
    foundation = {
      state_bucket_arn = "arn:aws:s3:::acme-technologies-tfstate"
      hosted_zone_arn  = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    }
  }
  name_root = "acme-technologies"
}

# Names match the roles infra-ci-roles created, so adopting them keeps their
# ARNs.
run "role_identity_matches_infra_ci_roles" {
  command = plan

  assert {
    condition     = module.role.name == "acme-technologies-infra-ci-apply"
    error_message = "the role must be named <name_root>-<project>-ci-apply"
  }

  assert {
    condition     = local.name == "acme-technologies-infra-ci-apply" && module.role.tags == tomap({ Component = "ci", Name = "acme-technologies-infra-ci-apply" })
    error_message = "the role must carry Component = ci and Name = <role name>"
  }

  assert {
    condition     = output.role_name == module.role.name && output.role_arn == module.role.arn
    error_message = "role_name and role_arn must expose the role"
  }
}

run "trusts_the_environment_only" {
  command = plan

  assert {
    condition     = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == ["repo:example-org/acme-technologies-infra:environment:prod"]
    error_message = "the apply role must trust only environment:prod by default"
  }

  assert {
    condition     = jsondecode(module.role.assume_role_policy).Statement[0].Sid == "GitHubProdEnvironment"
    error_message = "the trust statement Sid must be GitHubProdEnvironment"
  }
}

run "trusts_a_repository_alias_for_the_environment_only" {
  command = plan

  variables {
    repository_aliases = ["example-org/jaws"]
  }

  assert {
    condition = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org/acme-technologies-infra:environment:prod",
      "repo:example-org/jaws:environment:prod",
    ]
    error_message = "the apply role must trust the alias for environment:prod only"
  }
}

run "trusts_a_transferred_repository_under_its_new_owner_id" {
  command = plan

  variables {
    repository_aliases         = ["Some-Org/jaws"]
    repository_alias_owner_ids = { "Some-Org/jaws" = "359185083" }
    owner_id                   = "35950238"
    repository_id              = "123456789"
  }

  assert {
    condition = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@35950238/acme-technologies-infra@123456789:environment:prod",
      "repo:Some-Org@359185083/jaws@123456789:environment:prod",
    ]
    error_message = "the apply role must trust a transferred repository's alias under the new owner's ID"
  }
}

run "custom_environment" {
  command = plan

  variables {
    environment = "staging-eu"
  }

  assert {
    condition     = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == ["repo:example-org/acme-technologies-infra:environment:staging-eu"]
    error_message = "the apply role must trust environment:<environment>"
  }

  assert {
    condition     = jsondecode(module.role.assume_role_policy).Statement[0].Sid == "GitHubStagingEuEnvironment"
    error_message = "the trust statement Sid must be GitHub<Environment in PascalCase>Environment"
  }
}

run "no_additional_environments_changes_nothing" {
  command = plan

  variables {
    additional_environments = []
  }

  assert {
    condition     = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == ["repo:example-org/acme-technologies-infra:environment:prod"]
    error_message = "an empty additional_environments must leave the trust policy as it was"
  }

  assert {
    condition     = local.description == "terraform apply for example-org/acme-technologies-infra releases (prod environment)"
    error_message = "an empty additional_environments must leave the description as it was"
  }
}

run "trusts_each_additional_environment_in_the_immutable_form" {
  command = plan

  variables {
    additional_environments = ["prod-rollout"]
    owner_id                = "35950238"
    repository_id           = "123456789"
  }

  assert {
    condition = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@35950238/acme-technologies-infra@123456789:environment:prod",
      "repo:example-org@35950238/acme-technologies-infra@123456789:environment:prod-rollout",
    ]
    error_message = "each additional environment must add environment:<name> in the immutable form"
  }

  assert {
    condition     = jsondecode(module.role.assume_role_policy).Statement[0].Sid == "GitHubProdEnvironment"
    error_message = "the trust statement Sid must stay environment's"
  }

  assert {
    condition     = local.description == "terraform apply for example-org/acme-technologies-infra releases (prod, prod-rollout environments)"
    error_message = "the description must name every trusted environment"
  }
}

run "rejects_an_additional_environment_that_repeats_environment" {
  command = plan

  variables {
    additional_environments = ["prod"]
  }

  expect_failures = [var.additional_environments]
}

run "rejects_an_invalid_additional_environment" {
  command = plan

  variables {
    additional_environments = ["prod rollout"]
  }

  expect_failures = [var.additional_environments]
}

run "attaches_requested_policies_as_managed_policies" {
  command = plan

  assert {
    condition     = jsonencode(sort(keys(module.role.managed_policies))) == jsonencode(["foundation/manage", "foundation/read", "tfstate/write"])
    error_message = "each requested policy must be attached, keyed by its catalog name"
  }

  assert {
    condition     = length(module.role.inline_policies) == 0 && length(module.role.managed_policy_arns) == 0
    error_message = "the role must have no inline policies and no other managed policies, ReadOnlyAccess included"
  }
}

run "accepts_static_site_policies" {
  command = plan

  variables {
    project    = "guitar"
    repository = "example-org/guitar"
    policies   = ["tfstate/write", "static-site/read", "static-site/deploy"]
    policy_inputs = {
      tfstate = {
        bucket_arn = "arn:aws:s3:::acme-technologies-tfstate"
        prefix     = "project=guitar/"
      }
      static_site = {
        bucket_arn   = "arn:aws:s3:::acme-technologies-guitar"
        zone_id      = "Z0123456789ABCDEFGHIJ"
        record_names = ["guitar.acme-corp.example"]
      }
    }
  }

  assert {
    condition     = length(module.role.managed_policies) == 3
    error_message = "the apply role must accept static-site read and write policies"
  }
}

# expect_failures cannot reach a validation inside module.policies, so the
# allow-list itself is tested in ci-policies. This pins that the role asks the
# catalog for the apply allow-list: the role is part of every policy name.
run "requests_the_apply_allow_list" {
  command = plan

  assert {
    condition     = alltrue([for p, n in module.policies.names : startswith(n, "acme-technologies-infra-ci-apply-")])
    error_message = "the role must create its policies with role = apply"
  }
}

run "rejects_bad_environment" {
  command = plan

  variables {
    environment = "prod env"
  }

  expect_failures = [var.environment]
}

run "trusts_another_repository_for_the_environment_only" {
  command = plan

  variables {
    owner_id                = "35950238"
    repository_id           = "1420037633"
    additional_repositories = [{ repository = "acme/platform", owner_id = "10000099", repository_id = "20000099" }]
  }

  assert {
    condition = jsondecode(output.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@35950238/acme-technologies-infra@1420037633:environment:prod",
      "repo:acme@10000099/platform@20000099:environment:prod",
    ]
    error_message = "the apply role must trust another repository's environment under its own IDs, and nothing else"
  }

  assert {
    condition     = output.assume_role_policy == module.role.assume_role_policy
    error_message = "assume_role_policy must be the role's trust policy"
  }
}

run "trust_name_subject_keeps_the_name_form" {
  command = plan

  variables {
    owner_id           = "35950238"
    repository_id      = "123456789"
    trust_name_subject = true
  }

  assert {
    condition = jsonencode(jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]) == jsonencode([
      "repo:example-org/acme-technologies-infra:environment:prod",
      "repo:example-org@35950238/acme-technologies-infra@123456789:environment:prod",
    ])
    error_message = "trust_name_subject must keep the name form beside the immutable one"
  }
}
