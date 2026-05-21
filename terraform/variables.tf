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

variable "openai_api_key" {
  description = "OpenAI API key — stored in Secrets Manager, never injected as a plaintext env var."
  type        = string
  sensitive   = true
}

variable "openai_base_url" {
  description = "OpenAI-compatible base URL — stored in SSM Parameter Store. Leave empty to use the SDK default (api.openai.com)."
  type        = string
  default     = ""
}

variable "extra_env_vars" {
  description = "Additional environment variables injected into the agent runtime."
  type        = map(string)
  default     = {}
  sensitive   = true
}
