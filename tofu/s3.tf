# The app's buckets, in topia-sdk-prod (the default provider). One bucket per
# service for every environment: S3 names are global.
#
# Created only once var.create_buckets is true -- see README.md, "Bucket
# migration". Settings match the buckets they replace: SSE-S3, ACLs disabled,
# public read through the bucket policy, no versioning or lifecycle.
resource "aws_s3_bucket" "app" {
  for_each = local.created_buckets

  bucket = each.key
}

resource "aws_s3_bucket_public_access_block" "app" {
  for_each = local.created_buckets

  # ACLs stay blocked -- object ownership below turns them off entirely.
  block_public_acls  = true
  ignore_public_acls = true

  # Public POLICIES are allowed on purpose: the bucket policy grants anonymous
  # reads because the app hands out plain object URLs. Flipping either of
  # these to true rejects that policy.
  block_public_policy     = false
  restrict_public_buckets = false

  bucket = aws_s3_bucket.app[each.key].id
}

resource "aws_s3_bucket_ownership_controls" "app" {
  for_each = local.created_buckets

  bucket = aws_s3_bucket.app[each.key].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "app" {
  for_each = local.created_buckets

  bucket = aws_s3_bucket.app[each.key].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_cors_configuration" "app" {
  for_each = local.created_buckets

  bucket = aws_s3_bucket.app[each.key].id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = each.value.cors_methods
    allowed_origins = ["*"]
    expose_headers  = ["Access-Control-Allow-Origin"]
    max_age_seconds = each.value.cors_max_age
  }
}

# Ordering matters: a public policy is rejected while the public access block
# still has block_public_policy = true, so the block has to settle first.
resource "aws_s3_bucket_policy" "app" {
  for_each = local.created_buckets

  bucket = aws_s3_bucket.app[each.key].id
  policy = data.aws_iam_policy_document.bucket[each.key].json

  depends_on = [
    aws_s3_bucket_public_access_block.app,
    aws_s3_bucket_ownership_controls.app,
  ]
}
