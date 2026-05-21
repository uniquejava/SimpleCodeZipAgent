# ─────────────────────────────────────────────────────────────────────────────
# S3 Bucket — stores the CodeZip deployment package
#
# Bucket name is derived from agent_name + last 8 digits of account ID to
# stay globally unique without a random provider.
# ─────────────────────────────────────────────────────────────────────────────

locals {
  # Convert agent_name to a valid bucket-name segment (lowercase, no underscores)
  bucket_name = "${replace(lower(var.agent_name), "_", "-")}-code-${substr(data.aws_caller_identity.current.account_id, -8, -1)}"
}

resource "aws_s3_bucket" "code" {
  bucket        = local.bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "code" {
  bucket = aws_s3_bucket.code.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "code" {
  bucket = aws_s3_bucket.code.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "code" {
  bucket = aws_s3_bucket.code.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Expire non-current versions after 30 days to keep storage costs low
resource "aws_s3_bucket_lifecycle_configuration" "code" {
  bucket = aws_s3_bucket.code.id

  rule {
    id     = "expire-old-versions"
    status = "Enabled"

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}
