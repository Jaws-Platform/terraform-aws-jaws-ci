mock_provider "aws" {
  override_during = plan
}

variables {
  name        = "acme-handbook-ci-sync-mirror-sync"
  name_root   = "acme"
  project     = "handbook"
  bucket_name = "acme-handbook-mirror"
}

run "grants_exactly_list_put_and_delete" {
  command = plan

  assert {
    condition = sort(distinct(flatten([
      for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Action
    ]))) == tolist(["s3:DeleteObject", "s3:ListBucket", "s3:PutObject"])
    error_message = "mirror/sync grants three actions: no read, no version delete, no bucket configuration"
  }
}

run "objects_under_the_bucket_and_the_bucket_itself" {
  command = plan

  assert {
    condition = {
      for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Sid => s.Resource
      } == {
      ListMirrorBucket   = ["arn:aws:s3:::acme-handbook-mirror"]
      WriteMirrorObjects = ["arn:aws:s3:::acme-handbook-mirror/*"]
    }
    error_message = "listing is on the bucket, and writes are on its objects"
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_policy.this.policy).Statement : s.Action if s.Sid == "WriteMirrorObjects"
    ][0] == ["s3:PutObject", "s3:DeleteObject"]
    error_message = "the object statement adds, replaces and removes current objects"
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
    condition     = aws_iam_policy.this.description == "CI policy mirror/sync: list the project's mirror bucket, and add, replace and remove its current objects"
    error_message = "the policy description must never change: it forces replacement"
  }
}
