# ─────────────────────────────────────────────────────────────────────────────
# Build & Upload — packages the Python source + arm64 dependencies into a zip
# and uploads it to S3.
#
# How re-deploys work:
#   1. local.source_hash changes when any .py / pyproject.toml / uv.lock changes
#   2. null_resource.build detects trigger change → re-runs build.sh
#   3. aws_s3_object.deployment_zip re-uploads (etag driven by source_hash)
#   4. aws_bedrockagentcore_agent_runtime picks up _CODE_VERSION env var change
#      → AgentCore re-fetches the zip from S3
# ─────────────────────────────────────────────────────────────────────────────

locals {
  app_src_dir = "${path.module}/../app/SimpleCodeZipAgent"
  build_dir   = "${path.module}/.build"
  zip_path    = "${local.build_dir}/deployment.zip"
  zip_s3_key  = "${var.agent_name}/deployment.zip"

  # Hash across all source files that should trigger a rebuild.
  # Walking explicit sub-paths avoids accidentally hashing .venv/.
  _py_files = sort(flatten([
    fileset(local.app_src_dir, "*.py"),
    fileset(local.app_src_dir, "model/*.py"),
    fileset(local.app_src_dir, "mcp_client/*.py"),
  ]))
  source_hash = sha256(join("", concat(
    [for f in local._py_files : filesha256("${local.app_src_dir}/${f}")],
    [filesha256("${local.app_src_dir}/pyproject.toml")],
    [filesha256("${local.app_src_dir}/uv.lock")],
  )))
}

# Runs build.sh whenever source changes.
# The script installs linux/arm64 binary wheels + copies source → creates zip.
resource "null_resource" "build" {
  triggers = {
    source_hash = local.source_hash
  }

  provisioner "local-exec" {
    command = "bash ${path.module}/build.sh"
    environment = {
      APP_DIR   = abspath("${path.module}/../app/SimpleCodeZipAgent")
      BUILD_DIR = abspath("${path.module}/.build")
      ZIP_PATH  = abspath("${path.module}/.build/deployment.zip")
    }
  }
}

resource "aws_s3_object" "deployment_zip" {
  bucket = aws_s3_bucket.code.id
  key    = local.zip_s3_key
  source = local.zip_path

  # etag drives S3 re-upload detection without reading the file at plan time
  etag = null_resource.build.triggers["source_hash"]

  depends_on = [null_resource.build]
}
