# private-site/manage

Build and change the platform's private sites, for the platform's apply role.
It covers:

- the CloudFront distributions, with their origin access controls, response
  headers policies and origin request policies;
- their ACM certificates, and the sign-in domain's;
- the Lambda@Edge sign-in functions `<name_root>-*-sign-in`, their published
  versions and their replication;
- the platform's Cognito user pool, with its custom sign-in domain, app
  clients, managed login branding, users, groups and memberships.

It is write-only: pair it with
[`private-site/read`](https://github.com/Jaws-Platform/terraform-aws-jaws-ci/tree/main/modules/ci-policies/private-site/read)
for refresh. That pairing also supplies the `lambda:GetFunction` that CloudFront
checks when it attaches a function to a distribution. The site's bucket, the
function's execution role and the DNS records are
[`foundation/manage`](https://github.com/Jaws-Platform/terraform-aws-jaws-ci/tree/main/modules/ci-policies/foundation/manage)'s.

How it is scoped:

- **Tag.** Distributions, certificates and user pools are created only with
  `ManagedBy = <managed_by>` in the request. They are changed, retagged or
  deleted only while they carry that tag, except `cloudfront:UpdateDistribution`,
  which Cognito's custom domain needs on `*` (see the table below).
  Certificates are requested with DNS validation only.
- **The tag is the platform's, not the private sites'.** The platform stamps
  `ManagedBy` on everything it builds, so the tag-scoped statements also reach
  its other distributions and certificates: static sites, previews and the
  monitoring node's off-hours page. When a resource is created with tags, IAM puts those tags in
  `aws:ResourceTag`, so the create's own tagging check (`cloudfront:TagResource`,
  `acm:AddTagsToCertificate`, `cognito-idp:TagResource`) passes through the
  tag-scoped statements.
- **Name.** Lambda reaches only the sign-in functions,
  `<name_root>-*-sign-in`, and their versions, in `us-east-1`: no other
  `<name_root>-*` function. `iam:PassRole` reaches only the roles of the same
  name, passed to `lambda.amazonaws.com`.

What it can't do:

- It can't delete the user pool or set a user's password.
- It can't pass any other role, or pass a role to any service but Lambda.
- It can't touch a CloudFront Function, a cache policy, an invalidation, a
  bucket or a record.
- It can't create Lambda@Edge's service-linked roles. A distribution's first
  edge function makes CloudFront create `AWSServiceRoleForLambdaReplicator` and
  `AWSServiceRoleForCloudFrontLogger` with the caller's
  `iam:CreateServiceLinkedRole`. Give `foundation/manage`
  `service_linked_role_services = ["replicator.lambda.amazonaws.com", "logger.cloudfront.amazonaws.com"]`,
  or have an administrator create them once.

What it can't scope, and why:

| Permission | Why it is `*` |
|---|---|
| `cloudfront:CreateDistribution`, `acm:RequestCertificate`, `cognito-idp:CreateUserPool` | Create actions take no resource ARN. CloudFront's guide says to name `*` for `CreateDistribution`, not `distribution/*`. Each is conditioned on `aws:RequestTag/ManagedBy` instead. |
| Create, update and delete of origin access controls, response headers policies and origin request policies | They take no tag and have random IDs. The apply role can change any of them in the account. |
| `cloudfront:UpdateDistribution` in `ManageUserPoolDomains` | A Cognito custom domain requires permission to update CloudFront distributions (Cognito's guide, "Using your own domain for managed login"). The distribution is Cognito's, in an account AWS owns, so it can't be named or tagged. As a result, `UpdateDistribution` reaches every distribution in the account, whether or not it carries the tag. |

Class: **write**. Only the apply role takes it, and that role trusts a GitHub
environment, so no pull request can change a private site, a function or the
user pool.

Part of the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog. Request it from `ci-apply-role`
with `policies = ["private-site/read", "private-site/manage"]` and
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
| managed\_by | Value of the `ManagedBy` tag on every resource the platform builds, for example `JAWS`. Distributions, certificates and user pools are created only with it and changed only while they carry it, except `cloudfront:UpdateDistribution`, which Cognito's custom domain needs on every distribution. Every resource the platform builds carries it, so the policy reaches the platform's other distributions and certificates too, not only private sites'. | `string` | n/a | yes |
| name | Name of the managed policy, for example `acme-infra-ci-apply-private-site-manage`. | `string` | n/a | yes |
| name\_root | Prefix of resource names, in kebab-case. The sign-in functions and their execution roles must be named `<name_root>-*-sign-in`. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the managed policy. |
| name | Name of the managed policy. |
| policy | The policy document as a JSON string. |
<!-- END_TF_DOCS -->
