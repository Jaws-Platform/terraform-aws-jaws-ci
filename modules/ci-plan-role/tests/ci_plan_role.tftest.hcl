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
  project           = "guitar"
  repository        = "example-org/guitar"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  policies          = ["tfstate/read", "static-site/read"]

  policy_inputs = {
    tfstate = {
      bucket_arn = "arn:aws:s3:::acme-technologies-tfstate"
      prefix     = "project=guitar/"
    }
    static_site = {
      bucket_arn = "arn:aws:s3:::acme-technologies-guitar"
      zone_id    = "Z0123456789ABCDEFGHIJ"
    }
  }
  name_root = "acme-technologies"
}

run "role_identity" {
  command = plan

  assert {
    condition     = module.role.name == "acme-technologies-guitar-ci-plan"
    error_message = "the role must be named <name_root>-<project>-ci-plan"
  }

  assert {
    condition     = module.role.tags == tomap({ Component = "ci", Name = "acme-technologies-guitar-ci-plan" })
    error_message = "the role must carry Component = ci and Name = <role name>"
  }

  assert {
    condition     = output.role_name == module.role.name && output.role_arn == module.role.arn
    error_message = "role_name and role_arn must expose the role"
  }
}

run "trusts_main_when_asked" {
  command = plan

  variables {
    owner_id           = "35950238"
    repository_id      = "123456789"
    trust_name_subject = true
    trust_main         = true
  }

  assert {
    condition = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org/guitar:pull_request",
      "repo:example-org/guitar:ref:refs/heads/main",
      "repo:example-org@35950238/guitar@123456789:pull_request",
      "repo:example-org@35950238/guitar@123456789:ref:refs/heads/main",
    ]
    error_message = "trust_main must add exactly ref:refs/heads/main, in every subject form the role trusts"
  }

  assert {
    condition     = length(jsondecode(module.role.assume_role_policy).Statement) == 1 && jsondecode(module.role.assume_role_policy).Statement[0].Sid == "GitHubPullRequests"
    error_message = "main joins the one trust statement, whose Sid stays GitHubPullRequests"
  }
}

run "trusts_pull_requests_only" {
  command = plan

  variables {
    owner_id      = "35950238"
    repository_id = "123456789"
  }

  assert {
    condition = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@35950238/guitar@123456789:pull_request",
    ]
    error_message = "the plan role must trust only pull_request, in the immutable form"
  }

  assert {
    condition     = jsondecode(module.role.assume_role_policy).Statement[0].Sid == "GitHubPullRequests"
    error_message = "the trust statement Sid must be GitHubPullRequests"
  }
}

run "trusts_a_repository_alias_for_pull_requests_only" {
  command = plan

  variables {
    repository_aliases = ["example-org/six-strings"]
    owner_id           = "35950238"
    repository_id      = "123456789"
  }

  assert {
    condition = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@35950238/guitar@123456789:pull_request",
      "repo:example-org@35950238/six-strings@123456789:pull_request",
    ]
    error_message = "the plan role must trust the alias for pull_request only, with the same IDs"
  }
}

run "trusts_a_transferred_repository_under_its_new_owner_id" {
  command = plan

  variables {
    repository_aliases         = ["Some-Org/guitar"]
    repository_alias_owner_ids = { "Some-Org/guitar" = "359185083" }
    owner_id                   = "35950238"
    repository_id              = "123456789"
  }

  assert {
    condition = jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@35950238/guitar@123456789:pull_request",
      "repo:Some-Org@359185083/guitar@123456789:pull_request",
    ]
    error_message = "the plan role must trust a transferred repository's alias under the new owner's ID"
  }
}

run "attaches_requested_policies_as_managed_policies" {
  command = plan

  assert {
    condition     = jsonencode(sort(keys(module.role.managed_policies))) == jsonencode(["static-site/read", "tfstate/read"])
    error_message = "each requested policy must be attached, keyed by its catalog name"
  }

  assert {
    condition     = length(module.role.inline_policies) == 0 && length(module.role.managed_policy_arns) == 0
    error_message = "the role must have no inline policies and no other managed policies"
  }

  assert {
    condition     = jsonencode(output.policy_arns) == jsonencode(module.role.managed_policies)
    error_message = "policy_arns must be the attached policies"
  }
}

# expect_failures cannot reach a validation inside module.policies, so the
# allow-list itself is tested in ci-policies. This pins that the role asks the
# catalog for the plan allow-list: the role is part of every policy name.
run "requests_the_plan_allow_list" {
  command = plan

  assert {
    condition     = alltrue([for p, n in module.policies.names : startswith(n, "acme-technologies-guitar-ci-plan-")])
    error_message = "the role must create its policies with role = plan"
  }
}

run "accepts_compute_read" {
  command = plan

  variables {
    policies = ["compute/read"]
  }

  assert {
    condition     = module.policies.names["compute/read"] == "acme-technologies-guitar-ci-plan-compute-read"
    error_message = "the plan role accepts compute/read"
  }
}

run "trusts_another_repository_for_pull_requests_only" {
  command = plan

  variables {
    owner_id                = "35950238"
    repository_id           = "1420037633"
    additional_repositories = [{ repository = "acme/platform", owner_id = "10000099", repository_id = "20000099" }]
  }

  assert {
    condition = jsondecode(output.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@35950238/guitar@1420037633:pull_request",
      "repo:acme@10000099/platform@20000099:pull_request",
    ]
    error_message = "the plan role must trust another repository's pull requests under its own IDs, and nothing else"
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
      "repo:example-org/guitar:pull_request",
      "repo:example-org@35950238/guitar@123456789:pull_request",
    ])
    error_message = "trust_name_subject must keep the name form beside the immutable one"
  }
}
