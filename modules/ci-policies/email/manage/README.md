# email/manage

Read and decrypt the email **write** credential: one SSM SecureString parameter,
`arn:aws:ssm:us-east-1:<account>:parameter/<name_root>/email/credentials/write`.
It grants `ssm:GetParameter` on that parameter and `kms:Decrypt` only for that
parameter's encryption context, through SSM in us-east-1, and nothing else.
The ARN must end `/email/credentials/write`; the read credential and any
wildcard are refused. Class: **write**, so only the apply role accepts it.

Part of the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog. Request it from a CI role module
with `policies = ["email/manage"]` and
`policy_inputs = { email = { write_parameter_arn = "..." } }`; it is not meant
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
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| credential\_parameter\_arn | ARN of the one SSM SecureString parameter holding the email write credential, `arn:aws:ssm:us-east-1:<account>:parameter/<name_root>/email/credentials/write`. The policy may read and decrypt this parameter only. | `string` | n/a | yes |
| name | Name of the managed policy, for example `acme-email-ci-apply-email-manage`. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the managed policy. |
| name | Name of the managed policy. |
| policy | The policy document as a JSON string. |
<!-- END_TF_DOCS -->
