# ─────────────────────────────────────────────────────────────────────────────
# Secrets Manager — OpenAI API key
# ─────────────────────────────────────────────────────────────────────────────

resource "aws_secretsmanager_secret" "openai_api_key" {
  name                    = "${var.agent_name}/openai-api-key"
  description             = "OpenAI API key for ${var.agent_name}"
  recovery_window_in_days = 0 # allow immediate deletion on terraform destroy
}

resource "aws_secretsmanager_secret_version" "openai_api_key" {
  secret_id     = aws_secretsmanager_secret.openai_api_key.id
  secret_string = var.openai_api_key
}

# ─────────────────────────────────────────────────────────────────────────────
# SSM Parameter Store — OpenAI base URL
# ─────────────────────────────────────────────────────────────────────────────

resource "aws_ssm_parameter" "openai_base_url" {
  count = var.openai_base_url != "" ? 1 : 0

  name  = "/${var.agent_name}/openai-base-url"
  type  = "String"
  value = var.openai_base_url
}
