# ecr-public/pull

Log in to ECR Public (`ecr-public:GetAuthorizationToken` and
`sts:GetServiceBearerToken`, neither of which has resource-level support) so a
job can pull public images as an authenticated caller. ECR Public limits
anonymous pulls by source address, which GitHub's hosted runners share, so an
anonymous pull can fail with `429 Too Many Requests`. An authenticated pull has
its own limit. The bearer token is not limited by condition: ECR Public sets no
condition key for it, so it is granted as AWS's managed ECR Public policies
grant it. A role requests it when its jobs build from an image kept on ECR
Public.
Class: **common**, so every role accepts it. It takes no `policy_inputs`.

Part of the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog. Request it from a CI role module
with `policies = ["ecr-public/pull"]`; it is not meant to be called directly.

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
| name | Name of the managed policy, for example `acme-guitar-ci-release-ecr-public-pull`. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the managed policy. |
| name | Name of the managed policy. |
| policy | The policy document as a JSON string. |
<!-- END_TF_DOCS -->
