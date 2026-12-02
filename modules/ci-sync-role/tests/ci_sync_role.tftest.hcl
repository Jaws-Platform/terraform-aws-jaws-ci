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
  name_root         = "acme"
  project           = "handbook"
  repository        = "acme/handbook"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  policies          = ["mirror/sync"]
  policy_inputs     = { mirror = { bucket_name = "acme-handbook-mirror" } }
}

run "role_identity" {
  command = plan

  assert {
    condition     = module.role.name == "acme-handbook-ci-sync"
    error_message = "the role must be named <name_root>-<project>-ci-sync"
  }

  assert {
    condition     = module.role.tags == tomap({ Component = "ci", Name = "acme-handbook-ci-sync" })
    error_message = "the role must carry Component = ci and Name = <role name>"
  }

  assert {
    condition     = output.role_name == module.role.name && output.role_arn == module.role.arn
    error_message = "role_name and role_arn must expose the role"
  }
}

run "trusts_the_main_branch_only" {
  command = plan

  assert {
    condition     = jsonencode(flatten([jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]])) == jsonencode(["repo:acme/handbook:ref:refs/heads/main"])
    error_message = "the role must trust the repository's main branch and nothing else"
  }

  assert {
    condition     = !contains(keys(jsondecode(module.role.assume_role_policy).Statement[0].Condition), "StringLike")
    error_message = "the branch is matched exactly: a StringLike subject would let a pattern of branches assume the role"
  }

  assert {
    condition = (
      jsondecode(module.role.assume_role_policy).Statement[0].Sid == "GitHubBranch" &&
      jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"
    )
    error_message = "trust statement Sid GitHubBranch with the STS audience"
  }
}

run "trusts_only_the_immutable_form_with_ids" {
  command = plan

  variables {
    owner_id      = "1"
    repository_id = "2"
  }

  assert {
    condition = jsonencode(flatten([jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]])) == jsonencode([
      "repo:acme@1/handbook@2:ref:refs/heads/main",
    ])
    error_message = "with both IDs the role trusts the immutable subject of main, and nothing else"
  }
}

run "custom_branch" {
  command = plan

  variables {
    branch = "trunk"
  }

  assert {
    condition     = alltrue([for s in flatten([jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]]) : endswith(s, ":ref:refs/heads/trunk")])
    error_message = "branch sets the one trusted branch"
  }
}

run "rejects_a_branch_pattern" {
  command = plan

  variables {
    branch = "main*"
  }

  expect_failures = [var.branch]
}

run "rejects_a_single_character_wildcard" {
  command = plan

  variables {
    branch = "main?"
  }

  expect_failures = [var.branch]
}

# A full ref would build refs/heads/refs/heads/main: a role nothing can assume.
run "rejects_a_full_ref" {
  command = plan

  variables {
    branch = "refs/heads/main"
  }

  expect_failures = [var.branch]
}

run "policies_come_from_the_catalog" {
  command = plan

  assert {
    condition     = module.policies.names["mirror/sync"] == "acme-handbook-ci-sync-mirror-sync"
    error_message = "the sync policy comes from ci-policies with role = sync"
  }

  assert {
    condition     = jsonencode(keys(output.policy_arns)) == jsonencode(["mirror/sync"])
    error_message = "policy_arns names exactly the requested policies"
  }
}

run "accepts_the_image_pull" {
  command = plan

  variables {
    policies = ["mirror/sync", "ecr/pull"]
    policy_inputs = {
      mirror = { bucket_name = "acme-handbook-mirror" }
      ecr    = { repository_arn = "arn:aws:ecr:us-east-1:123456789012:repository/acme-platform" }
    }
  }

  assert {
    condition     = module.policies.names["ecr/pull"] == "acme-handbook-ci-sync-ecr-pull"
    error_message = "the sync role accepts the common policy ecr/pull, for the image its job runs"
  }
}

run "accepts_private_site_deploy" {
  command = plan

  variables {
    project  = "internal"
    policies = ["private-site/deploy", "ecr/pull"]
    policy_inputs = {
      private_site = {
        bucket_name      = "acme-internal"
        distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E1234567890ABC"
      }
      ecr = { repository_arn = "arn:aws:ecr:us-east-1:123456789012:repository/acme-platform" }
    }
  }

  assert {
    condition     = module.policies.names["private-site/deploy"] == "acme-internal-ci-sync-private-site-deploy"
    error_message = "the sync role accepts private-site/deploy"
  }
}

run "rejects_private_site_manage" {
  command = plan

  variables {
    policies = ["private-site/manage"]
  }

  expect_failures = [var.policies]
}

run "rejects_read_and_write_policies" {
  command = plan

  variables {
    policies = ["mirror/read"]
  }

  expect_failures = [var.policies]
}

run "rejects_a_name_over_64_characters" {
  command = plan

  variables {
    project       = "a-project-name-that-is-far-too-long-for-an-iam-role-name"
    policy_inputs = { mirror = { bucket_name = "acme-a-project-name-that-is-far-too-long-for-an-iam-role-name-mirror" } }
  }

  expect_failures = [var.project]
}

run "trust_name_subject_keeps_the_name_form" {
  command = plan

  variables {
    owner_id           = "1"
    repository_id      = "2"
    trust_name_subject = true
  }

  assert {
    condition = jsonencode(jsondecode(module.role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]) == jsonencode([
      "repo:acme/handbook:ref:refs/heads/main",
      "repo:acme@1/handbook@2:ref:refs/heads/main",
    ])
    error_message = "trust_name_subject must keep the name form beside the immutable one"
  }
}
