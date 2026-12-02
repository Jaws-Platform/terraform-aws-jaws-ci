locals {
  name = "${var.name_root}-${var.project}-ci-sync"
}

module "policies" {
  source = "../ci-policies"

  name_root         = var.name_root
  project           = var.project
  role              = "sync"
  oidc_provider_arn = var.oidc_provider_arn
  policies          = var.policies
  policy_inputs     = var.policy_inputs
}

module "role" {
  source = "../github-oidc-role"

  name               = local.name
  description        = "mirror sync for ${var.repository}'s ${var.branch} branch"
  repository         = var.repository
  owner_id           = var.owner_id
  repository_id      = var.repository_id
  trust_name_subject = var.trust_name_subject
  oidc_provider_arn  = var.oidc_provider_arn

  # One branch, with no wildcard (var.branch refuses one), so github-oidc-role
  # matches it with StringEquals: no pull request, tag or other branch can
  # assume the role.
  subjects            = ["ref:refs/heads/${var.branch}"]
  trust_statement_sid = "GitHubBranch"
  component           = "ci"
  name_tag            = local.name

  managed_policies = module.policies.arns
}
