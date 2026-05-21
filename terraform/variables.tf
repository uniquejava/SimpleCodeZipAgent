variable "aws_region" {
  description = "AWS region to deploy the AgentCore Runtime"
  type        = string
  default     = "ap-northeast-1"
}

variable "agent_name" {
  description = "Name for the AgentCore Runtime. Must start with a letter, alphanumeric + underscores, max 48 chars."
  type        = string
  default     = "SimpleCodeZipAgent"

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", var.agent_name))
    error_message = "agent_name must start with a letter, use only alphanumeric/underscores, max 48 chars."
  }
}

variable "extra_env_vars" {
  description = <<-EOT
    Additional environment variables injected into the agent runtime.
    Use this to pass credentials or config your agent code reads via os.getenv().
    Example (terraform.tfvars):
      extra_env_vars = {
        OPENAI_API_KEY = "sk-..."
      }
    Note: For production, consider Secrets Manager + a retrieval pattern instead of
    passing secrets as plaintext env vars.
  EOT
  type        = map(string)
  default     = {}
  sensitive   = true
}
