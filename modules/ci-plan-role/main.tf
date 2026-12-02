locals {
  name = "${var.name_root}-${var.project}-ci-plan"
}

module "policies" {
  source = "../ci-policies"

  name_root         = var.name_root
  project           = var.project
  role              = "plan"
  oidc_provider_arn = var.oidc_provider_arn
  policies          = var.policies
  policy_inputs     = var.policy_inputs
}

module "role" {
  source = "../github-oidc-role"

  name                       = local.name
  description                = "terraform plan for ${var.repository} pull requests (read-only)"
  repository                 = var.repository
  repository_aliases         = var.repository_aliases
  repository_alias_owner_ids = var.repository_alias_owner_ids
  additional_repositories    = var.additional_repositories
  owner_id                   = var.owner_id
  repository_id              = var.repository_id
  trust_name_subject         = var.trust_name_subject
  oidc_provider_arn          = var.oidc_provider_arn
  subjects                   = ["pull_request"]
  trust_statement_sid        = "GitHubPullRequests"
  component                  = "ci"
  name_tag                   = local.name

  managed_policies = module.policies.arns
}
