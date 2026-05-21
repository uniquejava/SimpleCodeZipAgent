# ─────────────────────────────────────────────────────────────────────────────
# AgentCore Runtime (CodeZip)
#
# Terraform resource: aws_bedrockagentcore_agent_runtime
# Requires: hashicorp/aws >= 6.22.0 (adds code_configuration / CodeZip support)
# Ref: https://github.com/hashicorp/terraform-provider-aws/issues/45040
# ─────────────────────────────────────────────────────────────────────────────

resource "aws_bedrockagentcore_agent_runtime" "main" {
  agent_runtime_name = var.agent_name
  description        = "CodeZip runtime for ${var.agent_name}"
  role_arn           = aws_iam_role.agent_runtime.arn

  agent_runtime_artifact {
    code_configuration {
      code {
        s3 {
          bucket = aws_s3_bucket.code.id
          prefix = local.zip_s3_key
        }
      }
      # Wrap entrypoint with OTel auto-instrumentation.
      # The runtime executes: opentelemetry-instrument main.py
      entry_point = ["opentelemetry-instrument", "main.py"]
      runtime = "PYTHON_3_13"
    }
  }

  network_configuration {
    network_mode = "PUBLIC"
  }

  protocol_configuration {
    server_protocol = "HTTP"
  }

  # _CODE_VERSION changes whenever source changes, which tells AgentCore to
  # re-fetch the zip from S3. Without this, a new upload won't be noticed.
  environment_variables = merge(
    var.extra_env_vars,
    {
      _CODE_VERSION             = null_resource.build.triggers["source_hash"]
      OPENAI_API_KEY_SECRET_ARN = aws_secretsmanager_secret.openai_api_key.arn
    },
    var.openai_base_url != "" ? {
      OPENAI_BASE_URL_PARAMETER_NAME = aws_ssm_parameter.openai_base_url[0].name
    } : {}
  )

  depends_on = [aws_s3_object.deployment_zip]
}
