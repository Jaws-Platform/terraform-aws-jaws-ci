locals {
  # GitHub issues the `sub` claim in one of two shapes depending on the
  # repository's OIDC settings: the name form repo:<owner>/<name> and the
  # immutable form repo:<owner>@<owner_id>/<name>@<repository_id>. A name can
  # change hands (a rename, a transfer, a deleted owner); an ID never does. A
  # repository that issues the immutable form never presents the name form, so
  # when both IDs are known the role trusts the immutable form only, and the
  # name form only where `trust_name_subject` keeps it for a repository that
  # still issues it. Without the IDs the name form is all there is.
  #
  # `repository` first, then each alias (another name of the same repository,
  # for a rename or a transfer). A transfer changes the owner's ID as well as
  # its name, so an alias may carry its own; without one it has `owner_id`.
  repositories = concat([var.repository], var.repository_aliases)
  has_ids      = var.owner_id != null && var.repository_id != null

  # Then each additional repository (another repository, for example the one a
  # platform's workflows are moving to), trusted under its own IDs and its own
  # `trust_name_subject`.
  additional_with_ids = [for a in var.additional_repositories : a if a.owner_id != null && a.repository_id != null]
  additional_by_name = [
    for a in var.additional_repositories : a
    if a.owner_id == null || a.repository_id == null || a.trust_name_subject
  ]

  # Name forms first (the repository and its aliases, then the additional
  # repositories), then the immutable forms in the same order.
  subject_prefixes = concat(
    !local.has_ids || var.trust_name_subject ? [for r in local.repositories : "repo:${r}"] : [],
    [for a in local.additional_by_name : "repo:${a.repository}"],
    !local.has_ids ? [] : [
      for r in local.repositories : "repo:${split("/", r)[0]}@${lookup(var.repository_alias_owner_ids, r, var.owner_id)}/${split("/", r)[1]}@${var.repository_id}"
    ],
    [
      for a in local.additional_with_ids : "repo:${split("/", a.repository)[0]}@${a.owner_id}/${split("/", a.repository)[1]}@${a.repository_id}"
    ],
  )

  # Every prefix joined to every suffix, prefixes outermost, so any name-form
  # subjects come first and the immutable ones follow in the same order.
  subjects = flatten([
    for p in local.subject_prefixes : [for s in var.subjects : "${p}:${s}"]
  ])

  # IAM treats `*` and `?` as wildcards only under StringLike. Glob subjects
  # (release tags `ref:refs/tags/v*`) are matched there; exact ones stay under
  # StringEquals, so roles without globs keep their trust policy unchanged.
  exact_subjects = [for s in local.subjects : s if length(regexall("[*?]", s)) == 0]
  glob_subjects  = [for s in local.subjects : s if length(regexall("[*?]", s)) > 0]

  trust_condition = merge(
    {
      StringEquals = merge(
        { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" },
        length(local.exact_subjects) == 0 ? {} : { "token.actions.githubusercontent.com:sub" = local.exact_subjects },
      )
    },
    length(local.glob_subjects) == 0 ? {} : {
      StringLike = { "token.actions.githubusercontent.com:sub" = local.glob_subjects }
    },
  )

  tags = merge(
    var.name_tag == null ? {} : { Name = var.name_tag },
    { Component = var.component },
  )
}

resource "aws_iam_role" "this" {
  name                 = var.name
  description          = var.description
  max_session_duration = var.max_session_duration

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = var.trust_statement_sid
        Effect = "Allow"
        Principal = {
          Federated = var.oidc_provider_arn
        }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = local.trust_condition
      },
    ]
  })

  tags = local.tags
}

resource "aws_iam_role_policy" "this" {
  for_each = { for k, doc in var.inline_policies : k => jsonencode(doc) }

  name   = "${var.name}-${each.key}"
  role   = aws_iam_role.this.id
  policy = each.value
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = toset(var.managed_policy_arns)

  role       = aws_iam_role.this.name
  policy_arn = each.value
}

# Keyed by a caller-chosen name rather than the ARN, so the ARN of a policy
# created in the same run may be unknown until apply.
resource "aws_iam_role_policy_attachment" "keyed" {
  for_each = var.managed_policies

  role       = aws_iam_role.this.name
  policy_arn = each.value
}
