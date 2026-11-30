# static-site/deploy

Write access to one project's static site: create and manage its CloudFront
distributions, functions and ACM certificates (by `Project` tag), change only
its `record_names` and their ACM validation records, and publish content under
`prod/` and `dev/`. Grants no reads; pair it with `static-site/read`.
Class: **write**.

Record changes are also limited to the `A`, `AAAA` and `CNAME` record types:
a site creates alias records and CNAME certificate validation records, nothing
else. Without that limit, a site at the zone's apex could change the apex's
MX, SPF (`TXT`) and `_dmarc` records, which an email stack owns.

These are the resources of the
[`site-bucket`](https://registry.terraform.io/modules/Jaws-Platform/jaws-static-site/aws/latest/submodules/site-bucket),
[`static-site`](https://registry.terraform.io/modules/Jaws-Platform/jaws-static-site/aws/latest/submodules/static-site)
and [`preview-site`](https://registry.terraform.io/modules/Jaws-Platform/jaws-static-site/aws/latest/submodules/preview-site)
modules, and the zone of
[`hosted-zone`](https://registry.terraform.io/modules/Jaws-Platform/jaws-static-site/aws/latest/submodules/hosted-zone).

Part of the [`ci-policies`](https://registry.terraform.io/modules/Jaws-Platform/jaws-ci/aws/latest/submodules/ci-policies) catalog. Request it from a CI role module
with `policies = ["static-site/deploy"]`; it is not meant to be called directly.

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
| bucket\_arn | ARN of the project's site bucket (output `arn` of the `site-bucket` module). | `string` | n/a | yes |
| name | Name of the managed policy, for example `acme-guitar-ci-apply-static-site-deploy`. | `string` | n/a | yes |
| name\_root | Prefix of resource names, in kebab-case. CloudFront Functions are scoped to `<name_root>-<project>-*`. | `string` | n/a | yes |
| project | Project name in kebab-case. Tag-scoped statements require `Project = <project>`. | `string` | n/a | yes |
| record\_names | FQDNs the project may manage in the hosted zone, including the wildcard preview name (for example `["guitar.example.com", "dev.guitar.example.com", "*.preview.guitar.example.com"]`). ACM validation CNAMEs for these names are allowed automatically. | `list(string)` | n/a | yes |
| zone\_id | Route 53 hosted zone ID the project's records live in. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the managed policy. |
| name | Name of the managed policy. |
| policy | The policy document as a JSON string. |
<!-- END_TF_DOCS -->
