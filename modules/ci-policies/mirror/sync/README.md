# mirror/sync

List a mirror project's bucket, and add, replace and remove its current
objects, for `jaws mirror sync`.

- It reads no object back.
- It can't delete a version. On a versioned bucket a delete only adds a delete
  marker, so nothing this policy allows erases history.
- It can't change the bucket's configuration, policy or versioning.

Class: **sync**. Only a sync role takes it, and a sync role trusts one branch,
so no run of the `pull_request` event can write a mirror.

Part of the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog. Request it from a CI role module
with `policies = ["mirror/sync"]` and
`policy_inputs = { mirror = { bucket_name = "..." } }`; it is not meant
to be called directly.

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
| bucket\_name | The project's mirror bucket, named `<name_root>-<project>-mirror`. | `string` | n/a | yes |
| name | Name of the managed policy, for example `acme-handbook-ci-sync-mirror-sync`. | `string` | n/a | yes |
| name\_root | Prefix of resource names, in kebab-case. The mirror bucket must be named `<name_root>-<project>-mirror`. | `string` | n/a | yes |
| project | Project name in kebab-case. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the managed policy. |
| name | Name of the managed policy. |
| policy | The policy document as a JSON string. |
<!-- END_TF_DOCS -->
