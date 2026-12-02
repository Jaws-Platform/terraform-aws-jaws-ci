# private-site/deploy

List and write a private site's bucket under `prod/`, and invalidate its
CloudFront distribution, for the project's deploy workflow.

- It reads no object back.
- It can't delete a version.
- It can't change the distribution, the function or any policy.
- It can list the account's distributions (`cloudfront:ListDistributions`,
  which has no resource type, so it is on `*`). That shows each distribution's
  metadata, its ID, aliases and origins, and no content. The deploy command
  can't read the foundation's outputs, so it finds its distribution by alias,
  the site's domain. The invalidation stays pinned to that one distribution's
  ARN, so a wrong lookup can't land it anywhere else.

Class: **sync**. Only `ci-sync-role` takes it, and that role trusts one branch,
so no run of the `pull_request` event can deploy the site.

Part of the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog. Request it from `ci-sync-role`
with `policies = ["private-site/deploy"]` and
`policy_inputs = { private_site = { bucket_name = "...", distribution_arn = "..." } }`,
where `bucket_name` is `<name_root>-<project>`; it is not meant to be called
directly.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.11 |
| aws | ~> 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| aws | ~> 6.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_iam_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| bucket\_name | The project's private site bucket, named `<name_root>-<project>`. | `string` | n/a | yes |
| distribution\_arn | ARN of the project's CloudFront distribution, `arn:aws:cloudfront::<account>:distribution/<id>`. | `string` | n/a | yes |
| name | Name of the managed policy, for example `acme-handbook-ci-sync-private-site-deploy`. | `string` | n/a | yes |
| name\_root | Prefix of resource names, in kebab-case. The site bucket must be named `<name_root>-<project>`. | `string` | n/a | yes |
| project | Project name in kebab-case. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the managed policy. |
| name | Name of the managed policy. |
| policy | The policy document as a JSON string. |
<!-- END_TF_DOCS -->
