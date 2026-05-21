output "agent_runtime_id" {
  description = "AgentCore Runtime ID (used in API calls)"
  value       = aws_bedrockagentcore_agent_runtime.main.agent_runtime_id
}

output "agent_runtime_arn" {
  description = "AgentCore Runtime ARN"
  value       = aws_bedrockagentcore_agent_runtime.main.agent_runtime_arn
}

output "s3_bucket" {
  description = "S3 bucket holding the deployment zip"
  value       = aws_s3_bucket.code.bucket
}

output "s3_key" {
  description = "S3 key of the deployment zip"
  value       = aws_s3_object.deployment_zip.key
}

output "execution_role_arn" {
  description = "IAM execution role assumed by the AgentCore service"
  value       = aws_iam_role.agent_runtime.arn
}
