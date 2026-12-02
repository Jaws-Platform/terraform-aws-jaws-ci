# private-site/read

Read the platform's private sites, for the platform's plan role's refresh, and
for the apply role's alongside
[`private-site/manage`](https://github.com/Jaws-Platform/terraform-aws-jaws-ci/tree/main/modules/ci-policies/private-site/manage).
It reads:

- the distributions, certificates and user pools that carry
  `ManagedBy = <managed_by>`, with the pools' clients, managed login branding,
  users, groups and memberships;
- the sign-in functions `<name_root>-*-sign-in` and their versions, in
  `us-east-1`, and no other `<name_root>-*` function;
- origin access controls, response headers policies, origin request policies,
  the managed cache policies the distributions look up, and the user pool's
  domain.

Every action is a `Get`, `List` or `Describe`, except Cognito's two
administrative reads, `AdminGetUser` and `AdminListGroupsForUser`. Those are how
a user and a group membership are read.

- It writes nothing.
- It can't read a bucket or an object.
- It can't read a distribution, certificate or user pool that doesn't carry the
  tag. The platform stamps that tag on everything it builds, so this includes
  its other distributions and certificates (static sites, previews, the
  off-hours page), not only the private sites'.
- It does read the platform's users, their email addresses included. The hub's
  configuration already names them.
- `DescribeUserPoolClient` returns a confidential client's secret, so keep the
  pool's app clients public, without a secret, as the sign-in function's is.
- It reads a sign-in function's configuration, and `lambda:GetFunction`
  returns a link to download its package. That package holds the function's
  configuration, which has no secret in it.

What it can't scope, and why:

| Permission | Why it is `*` |
|---|---|
| `cloudfront:GetOriginAccessControl`, `GetResponseHeadersPolicy`, `GetOriginRequestPolicy`, `GetCachePolicy` | They take no tag and have random IDs, and the managed cache policies are AWS's. |
| `cognito-idp:DescribeUserPoolDomain` | It takes no resource ARN: it is looked up by the domain's name. It discloses the domain's pool and alias target only. |

Class: **read**. The plan role trusts pull requests, so unreviewed code can
read what this policy reads, and nothing else of the sites.

Part of the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog. Request it from `ci-plan-role`
with `policies = ["private-site/read"]` and
`policy_inputs = { private_site = { managed_by = "JAWS" } }`, where
`managed_by` is the `ManagedBy` tag the platform stamps on everything it
builds. It is not meant to be called directly.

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

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| managed\_by | Value of the `ManagedBy` tag on every resource the platform builds, for example `JAWS`. Distributions, certificates and user pools are read only while they carry it. | `string` | n/a | yes |
| name | Name of the managed policy, for example `acme-infra-ci-plan-private-site-read`. | `string` | n/a | yes |
| name\_root | Prefix of resource names, in kebab-case. The sign-in functions must be named `<name_root>-*-sign-in`. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the managed policy. |
| name | Name of the managed policy. |
| policy | The policy document as a JSON string. |
<!-- END_TF_DOCS -->
