# ci-sync-role

Part of [`Jaws-Platform/jaws-ci/aws`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest) · [Registry](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-sync-role) · [Source](https://github.com/Jaws-Platform/terraform-aws-jaws-ci/tree/main/modules/ci-sync-role)

The IAM role a project's sync workflow assumes through GitHub OIDC. For a
mirror project it makes the project's mirror bucket match its repository: list
the bucket, and add, replace and remove its current objects. For a private site
it uploads the site under `prod/` and invalidates its distribution. It trusts only
`repo:<repository>:ref:refs/heads/<branch>` (`main` by default) and is named
`<name_root>-<project>-ci-sync`. Built from
[`github-oidc-role`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/github-oidc-role) and
[`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies).

## Why one branch and not an environment

The apply roles trust a GitHub environment (`environment:prod`), which a
repository protects with deployment branches and reviewers. The sync role
trusts one branch instead:

- a private repository on GitHub's Free plan can have no environment, and
  this role works there: it needs no repository setting, only one workflow
  file;
- a run of the `pull_request` event, a tag or another branch never carries
  the subject `refs/heads/<branch>` for the repository, so none of them can
  write the mirror or deploy the site. The branch is matched exactly, with `StringEquals`: a
  pattern is refused, so a branch named `main-2` never matches `main`;
- **every workflow that runs in the branch's own context carries that
  subject**, not only a push to it: `pull_request_target`, `issue_comment`,
  `workflow_run`, `schedule` and a `workflow_dispatch` on the branch among
  them. The trust policy cannot tell these apart. So no workflow on the
  branch may check out and run a pull request's code in a job that has
  `id-token: write`;
- the trade-off is that anyone who can push to the branch can sync. That is
  why the role's policy is as small as it is: it can't read an object back,
  delete a version or change the bucket. With `mirror/sync` a bad push can only
  add versions and delete markers, which the bucket's owner can undo. With
  `private-site/deploy` a bad push can also overwrite or delete the live site
  under `prod/` and invalidate its cache. It still can't read an object,
  delete a version, or change the distribution, the function or any policy.
  It can list the account's distributions, their IDs, aliases and origins but
  no content, which is how the deploy command finds its own by the site's
  domain.

With `owner_id` and `repository_id` set (from `gh api users/<owner> --jq .id`
and `gh api repos/<owner>/<repo> --jq .id`), the role trusts GitHub's
immutable subject form `repo:<owner>@<owner_id>/<name>@<repository_id>:...`
only, never the name form `repo:<owner>/<name>:...`: a name can pass to another
repository, an ID never does. For a repository that still issues the name form
(one created before 2026-07-15 that has not opted in), `trust_name_subject = true`
keeps it beside the immutable one until the repository opts in. Without the IDs
the role trusts the name form.
The audience is pinned to `sts.amazonaws.com`.

## Permissions

The role has no permissions of its own. `policies` names managed policies
from the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog; this role accepts only
sync and common policies: `mirror/sync`, `private-site/deploy`, `ecr/pull`, `ecr-public/pull`. Anything else
fails at plan time. `mirror/sync` grants `s3:ListBucket` on the project's
mirror bucket, and `s3:PutObject` and `s3:DeleteObject` on its objects.
`private-site/deploy` grants `s3:ListBucket` (under `prod/`) on the site bucket,
`s3:PutObject` and `s3:DeleteObject` on its `prod/` objects,
`cloudfront:ListDistributions` on `*` (it has no resource type; the deploy
command finds its distribution by alias with it), and
`cloudfront:CreateInvalidation` on the project's distribution only.

## Usage

```hcl
module "handbook_sync" {
  source  = "Jaws-Platform/jaws-ci/aws//modules/ci-sync-role"
  version = "0.13.0" # x-release-please-version

  name_root         = "acme"
  project           = "handbook"
  repository        = "acme/handbook"
  owner_id          = "12345678"  # gh api users/acme --jq .id
  repository_id     = "123456789" # gh api repos/acme/handbook --jq .id
  oidc_provider_arn = data.aws_iam_openid_connect_provider.github.arn

  policies      = ["mirror/sync"]
  policy_inputs = { mirror = { bucket_name = "acme-handbook-mirror" } }
}
```

`data.aws_iam_openid_connect_provider.github` is the account's GitHub Actions
OIDC provider, looked up by its URL, `https://token.actions.githubusercontent.com`.
The [root README](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest) shows how to create it.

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
| name\_root | Prefix of the role and policy names, in kebab-case. The role is named `<name_root>-<project>-ci-sync`. | `string` | n/a | yes |
| oidc\_provider\_arn | ARN of the account's GitHub Actions OIDC provider (`token.actions.githubusercontent.com`). | `string` | n/a | yes |
| policies | Managed policies to create and attach, by catalog name. This role accepts only sync and common policies: `mirror/sync`, `private-site/deploy`, `ecr/pull`, `ecr-public/pull`. | `set(string)` | n/a | yes |
| project | Project in kebab-case, for example `handbook`. The role is named `<name_root>-<project>-ci-sync`, and `mirror/sync` is scoped to the project's mirror bucket, `<name_root>-<project>-mirror`. | `string` | n/a | yes |
| repository | GitHub repository whose workflows may assume the role, as `owner/repo`. | `string` | n/a | yes |
| branch | The one branch whose workflows may assume the role, by its name, for example `main`. The role trusts `ref:refs/heads/<branch>` exactly: a pattern is refused, since it would let other branches assume the role, and so is a full ref such as `refs/heads/main`. | `string` | `"main"` | no |
| owner\_id | Numeric GitHub ID of the repository owner (`gh api users/<owner> --jq .id`). When set together with `repository_id`, the role trusts GitHub's immutable subject form `repo:<owner>@<owner_id>/<name>@<repository_id>:...` instead of the name form (see `trust_name_subject`). | `string` | `null` | no |
| policy\_inputs | Values the requested policies are built from, one optional section per policy family. `mirror/sync` needs `mirror = { bucket_name }`, the project's mirror bucket; `private-site/deploy` needs `private_site = { bucket_name, distribution_arn }`; `ecr/pull` needs `ecr = { repository_arn }` (or `ecr = { repository_arns }` for several repositories, one policy each). The `ci-policies` module checks the shape. | `any` | `{}` | no |
| repository\_id | Numeric GitHub ID of the repository (`gh api repos/<owner>/<repo> --jq .id`). When set together with `owner_id`, the role trusts GitHub's immutable subject form instead of the name form. | `string` | `null` | no |
| trust\_name\_subject | Keep trusting GitHub's name subject form `repo:<owner>/<name>:...` for `repository` when `owner_id` and `repository_id` are set, beside the immutable form. Set it only for a repository that still issues the name form (one created before 2026-07-15 that has not opted in to immutable subjects), and remove it once the repository has. Without the IDs the name form is trusted regardless. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| policy\_arns | Map of requested policy (for example `mirror/sync`) to the ARN of the managed policy created for it and attached to the role. |
| role\_arn | ARN of the role, for `role-to-assume` in `aws-actions/configure-aws-credentials`. |
| role\_name | Name of the role. |
<!-- END_TF_DOCS -->
