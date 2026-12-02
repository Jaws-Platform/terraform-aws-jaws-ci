locals {
  name = "${var.name_root}-${var.project}-ci-apply"

  # GitHubProdEnvironment for `prod`, GitHubStagingEuEnvironment for `staging-eu`.
  apply_trust_sid = "GitHub${join("", [for w in split(" ", replace(replace(var.environment, "-", " "), "_", " ")) : title(w)])}Environment"

  # `environment` first, then each additional one, so a role without any keeps
  # its trust policy, Sid and description unchanged.
  environments = concat([var.environment], var.additional_environments)
  description = length(var.additional_environments) == 0 ? (
    "terraform apply for ${var.repository} releases (${var.environment} environment)"
  ) : "terraform apply for ${var.repository} releases (${join(", ", local.environments)} environments)"
}

module "policies" {
  source = "../ci-policies"

  name_root         = var.name_root
  project           = var.project
  role              = "apply"
  oidc_provider_arn = var.oidc_provider_arn
  policies          = var.policies
  policy_inputs     = var.policy_inputs
}

module "role" {
  source = "../github-oidc-role"

  name                       = local.name
  description                = local.description
  repository                 = var.repository
  repository_aliases         = var.repository_aliases
  repository_alias_owner_ids = var.repository_alias_owner_ids
  additional_repositories    = var.additional_repositories
  owner_id                   = var.owner_id
  repository_id              = var.repository_id
  trust_name_subject         = var.trust_name_subject
  oidc_provider_arn          = var.oidc_provider_arn
  subjects                   = [for e in local.environments : "environment:${e}"]
  trust_statement_sid        = local.apply_trust_sid
  component                  = "ci"
  name_tag                   = local.name

  managed_policies = module.policies.arns
}
