# ci-plan-role

Part of [`Jaws-Platform/jaws-ci/aws`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest) · [Registry](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-plan-role) · [Source](https://github.com/Jaws-Platform/terraform-aws-jaws-ci/tree/main/modules/ci-plan-role)

The IAM role a repository's pull request workflows assume through GitHub OIDC
to run `terraform plan`. It trusts `repo:<repository>:pull_request` and is
named `<name_root>-<project>-ci-plan`. Built from
[`github-oidc-role`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/github-oidc-role) and [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies).

With `owner_id` and `repository_id` set (from `gh api users/<owner> --jq .id`
and `gh api repos/<owner>/<repo> --jq .id`), the role trusts GitHub's
immutable subject form `repo:<owner>@<owner_id>/<name>@<repository_id>:...`
only, never the name form `repo:<owner>/<name>:...`: a name can pass to another
repository, an ID never does. For a repository that still issues the name form
(one created before 2026-07-15 that has not opted in), `trust_name_subject = true`
keeps it beside the immutable one until the repository opts in. Without the IDs
the role trusts the name form.
`additional_repositories` trusts other repositories the same way, each under its own IDs, and the `assume_role_policy` output is the trust policy, for tests.
The audience is pinned to `sts.amazonaws.com`.

## Permissions

The role has no permissions of its own. `policies` names managed policies from
the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog; each one is created for this
project and role as `<name_root>-<project>-ci-plan-<family>-<name>` and
attached. `policy_inputs` carries the values they are built from, one optional
section per policy family; only the sections the requested policies need are
required. The catalog README lists every policy, what it grants and the inputs
it needs.

This role accepts only read and common policies: `tfstate/read`,
`static-site/read`, `foundation/read`, `container/read`, `compute/read`,
`task/read`, `dataset/read`, `databricks/read`, `monitoring/read`,
`mirror/read`, `private-site/read`, `email/read`, `ecr/pull` and `ecr-public/pull`. Anything else fails at plan time. Any pull request branch in the
repository can assume the role, so it must never be able to write.

`policy_inputs` is passed through as `any` and typed by `ci-policies`. A
section or attribute it does not know is dropped silently, so a misspelt
optional attribute (for example `managed_bucket_pattern`) falls back to its
default.

## Usage

```hcl
module "ci_plan" {
  source  = "Jaws-Platform/jaws-ci/aws//modules/ci-plan-role"
  version = "0.12.0" # x-release-please-version

  name_root         = "acme"
  project           = "guitar"
  repository        = "acme/guitar"
  owner_id          = "12345678"  # gh api users/acme --jq .id
  repository_id     = "123456789" # gh api repos/acme/guitar --jq .id
  oidc_provider_arn = data.aws_iam_openid_connect_provider.github.arn

  policies = ["tfstate/read", "static-site/read"]

  policy_inputs = {
    tfstate     = { bucket_arn = module.state_bucket.arn, prefix = "project=guitar/" }
    static_site = { bucket_arn = module.site_bucket.arn, zone_id = module.zone.zone_id }
  }
}
```

`module.state_bucket`, `module.site_bucket` and `module.zone` are the
[`tfstate-bucket`](https://registry.terraform.io/modules/Jaws-Platform/jaws-foundation/aws/latest/submodules/tfstate-bucket),
[`site-bucket`](https://registry.terraform.io/modules/Jaws-Platform/jaws-static-site/aws/latest/submodules/site-bucket)
and [`hosted-zone`](https://registry.terraform.io/modules/Jaws-Platform/jaws-static-site/aws/latest/submodules/hosted-zone)
modules; any bucket ARN and zone ID will do.

`data.aws_iam_openid_connect_provider.github` is the account's GitHub Actions
OIDC provider, looked up by its URL, `https://token.actions.githubusercontent.com`.
The [root README](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest) shows how to create it.

For the stack that owns an account's shared resources (the state bucket, the
hosted zone, and every project's buckets, roles and policies), which is
typically applied once per account:

```hcl
module "infra_ci_plan" {
  source  = "Jaws-Platform/jaws-ci/aws//modules/ci-plan-role"
  version = "0.12.0" # x-release-please-version

  name_root         = "acme"
  project           = "infra"
  repository        = "acme/acme-infra"
  oidc_provider_arn = data.aws_iam_openid_connect_provider.github.arn

  policies = ["tfstate/read", "foundation/read"]

  policy_inputs = {
    tfstate    = { bucket_arn = module.state_bucket.arn, key = "project=infra/env=prod/infra-prod.tfstate" }
    foundation = { state_bucket_arn = module.state_bucket.arn, hosted_zone_arn = module.zone.arn }
  }
}
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.11 |
| aws | ~> 6.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| policies | ../ci-policies | n/a |
| role | ../github-oidc-role | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| name\_root | Prefix of the role and policy names, in kebab-case. The role is named `<name_root>-<project>-ci-plan`. | `string` | n/a | yes |
| oidc\_provider\_arn | ARN of the account's GitHub Actions OIDC provider (`token.actions.githubusercontent.com`). | `string` | n/a | yes |
| policies | Managed policies to create and attach, by catalog name. This role accepts only read and common policies: `tfstate/read`, `static-site/read`, `foundation/read`, `container/read`, `compute/read`, `task/read`, `dataset/read`, `databricks/read`, `monitoring/read`, `mirror/read`, `private-site/read`, `email/read`, `ecr/pull`, `ecr-public/pull`. | `set(string)` | n/a | yes |
| project | Project in kebab-case, for example `guitar` or `infra`. The role is named `<name_root>-<project>-ci-plan`, and static-site policies are scoped to resources tagged `Project = <project>`. | `string` | n/a | yes |
| repository | GitHub repository whose workflows may assume the role, as `owner/repo`. | `string` | n/a | yes |
| additional\_repositories | Other repositories whose workflows may assume the role, each trusted exactly like `repository` under its own IDs, for example the repository a platform's workflows are moving to. With both IDs, an entry is trusted in GitHub's immutable subject form only, unless its `trust_name_subject` keeps the name form beside it; without them, in the name form. | <pre>list(object({<br/>    repository         = string<br/>    owner_id           = optional(string)<br/>    repository_id      = optional(string)<br/>    trust_name_subject = optional(bool, false)<br/>  }))</pre> | `[]` | no |
| owner\_id | Numeric GitHub ID of the repository owner (`gh api users/<owner> --jq .id`). When set together with `repository_id`, the role trusts GitHub's immutable subject form `repo:<owner>@<owner_id>/<name>@<repository_id>:...` instead of the name form (see `trust_name_subject`). | `string` | `null` | no |
| policy\_inputs | Values the requested policies are built from, one optional section per policy family, for example `tfstate = { bucket_arn, key or prefix }`, `static_site = { bucket_arn, zone_id?, record_names? }` and `foundation = { state_bucket_arn, hosted_zone_arn }`. Only the sections the requested policies need are required. The `ci-policies` module documents every section and checks the shape. | `any` | `{}` | no |
| repository\_alias\_owner\_ids | Numeric GitHub owner ID of an alias whose owner is a different account from `repository`'s, keyed by the alias, for example `{ "new-org/example" = "123456789" }`: for a repository that is being transferred to another account, whose immutable subject then carries the new owner's ID. An alias without an entry is trusted with `owner_id`. | `map(string)` | `{}` | no |
| repository\_aliases | Other names the same repository is trusted under, as `owner/repo`, for example its new name while it is being renamed. Each is trusted exactly like `repository`, with the same `repository_id` and, unless `repository_alias_owner_ids` gives it another, the same `owner_id`. Remove an alias once no workflow run can carry it. | `list(string)` | `[]` | no |
| repository\_id | Numeric GitHub ID of the repository (`gh api repos/<owner>/<repo> --jq .id`). When set together with `owner_id`, the role trusts GitHub's immutable subject form instead of the name form. | `string` | `null` | no |
| trust\_main | Also trust the repository's `main` branch (`ref:refs/heads/main`), in every subject form the role trusts: a job on `main` with no environment, such as a release's plan before its prod approval. Pull requests can already assume the role with any branch's code, and a job on `main` runs only reviewed code, so it widens nothing a branch can reach. The trust statement's Sid stays `GitHubPullRequests`. | `bool` | `false` | no |
| trust\_name\_subject | Keep trusting GitHub's name subject form `repo:<owner>/<name>:...` for `repository` and its aliases when `owner_id` and `repository_id` are set, beside the immutable form. Set it only for a repository that still issues the name form (one created before 2026-07-15 that has not opted in to immutable subjects), and remove it once the repository has. Without the IDs the name form is trusted regardless. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| assume\_role\_policy | The role's trust policy, as JSON, so a caller can test who may assume the role. |
| policy\_arns | Map of requested policy (for example `static-site/read`) to the ARN of the managed policy created for it and attached to the role. |
| role\_arn | ARN of the role, for `role-to-assume` in `aws-actions/configure-aws-credentials`. |
| role\_name | Name of the role. |
<!-- END_TF_DOCS -->
