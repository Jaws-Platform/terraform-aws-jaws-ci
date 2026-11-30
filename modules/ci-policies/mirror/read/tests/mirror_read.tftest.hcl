mock_provider "aws" {
  override_during = plan
}

variables {
  name        = "acme-handbook-ci-plan-mirror-read"
  name_root   = "acme"
  project     = "handbook"
  bucket_name = "acme-handbook-mirror"
}

run "lists_the_mirror_bucket_and_nothing_else" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_policy.this.policy).Statement == [{
      Sid      = "ListMirrorBucket"
      Effect   = "Allow"
      Action   = ["s3:ListBucket"]
      Resource = ["arn:aws:s3:::acme-handbook-mirror"]
    }]
    error_message = "mirror/read is one statement: s3:ListBucket on the mirror bucket"
  }
}

run "rejects_another_projects_mirror" {
  command = plan

  variables {
    bucket_name = "acme-other-mirror"
  }

  expect_failures = [var.bucket_name]
}

run "rejects_a_bucket_that_is_not_the_mirror" {
  command = plan

  variables {
    bucket_name = "acme-handbook-records"
  }

  expect_failures = [var.bucket_name]
}

# `description` forces replacement of the policy; it is frozen.
run "description_is_frozen" {
  command = plan

  assert {
    condition     = aws_iam_policy.this.description == "CI policy mirror/read: list the project's mirror bucket"
    error_message = "the policy description must never change: it forces replacement"
  }
}
