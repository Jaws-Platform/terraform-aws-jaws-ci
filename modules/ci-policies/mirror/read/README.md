# mirror/read

List a mirror project's bucket, for `jaws mirror plan`. A listing shows key
names, sizes and ETags. It never reads an object.
Class: **read**.

Part of the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog. Request it from a CI role module
with `policies = ["mirror/read"]` and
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
| name | Name of the managed policy, for example `acme-handbook-ci-plan-mirror-read`. | `string` | n/a | yes |
| name\_root | Prefix of resource names, in kebab-case. The mirror bucket must be named `<name_root>-<project>-mirror`. | `string` | n/a | yes |
| project | Project name in kebab-case. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the managed policy. |
| name | Name of the managed policy. |
| policy | The policy document as a JSON string. |
<!-- END_TF_DOCS -->
