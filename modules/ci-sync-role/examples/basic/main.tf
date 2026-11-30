locals {
  # Modules take no tag map. Every resource inherits these through the
  # provider's default_tags, and each module adds `Component` (and `Name`).
  tags = {
    Organization = "acme"
    Project      = "infra"
    Environment  = "prod"
    Repository   = "acme/acme-infra"
    ManagedBy    = "terraform"
    Owner        = "platform-team"
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = local.tags
  }
}

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

module "handbook_sync" {
  source = "../../"

  name_root         = "acme"
  project           = "handbook"
  repository        = "acme/handbook"
  oidc_provider_arn = data.aws_iam_openid_connect_provider.github.arn

  policies      = ["mirror/sync"]
  policy_inputs = { mirror = { bucket_name = "acme-handbook-mirror" } }
}

output "role_arn" {
  value = module.handbook_sync.role_arn
}
