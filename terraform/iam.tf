# ─────────────────────────────────────────────────────────────────────────────
# AgentCore Runtime Execution Role
#
# This role is assumed by the bedrock-agentcore.amazonaws.com service to RUN
# the agent. It is NOT the caller identity (your IAM user/role used to deploy).
#
# Trust policy source:
#   https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-permissions.html
# ─────────────────────────────────────────────────────────────────────────────

resource "aws_iam_role" "agent_runtime" {
  name        = "${var.agent_name}-execution-role"
  description = "Execution role for AgentCore Runtime: ${var.agent_name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "AgentCoreAssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "bedrock-agentcore.amazonaws.com"
      }
      Action = "sts:AssumeRole"
      Condition = {
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current.account_id
        }
        ArnLike = {
          # Scope to all AgentCore resources in this account+region
          "aws:SourceArn" = "arn:aws:bedrock-agentcore:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "agent_runtime" {
  name = "${var.agent_name}-execution-policy"
  role = aws_iam_role.agent_runtime.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # CloudWatch Logs — runtime writes agent logs here
      # Log group path: /aws/bedrock-agentcore/runtimes/<agent-runtime-id>
      {
        Sid    = "CloudWatchCreateLogGroup"
        Effect = "Allow"
        Action = ["logs:DescribeLogStreams", "logs:CreateLogGroup"]
        Resource = [
          "arn:aws:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/bedrock-agentcore/runtimes/*"
        ]
      },
      {
        Sid    = "CloudWatchDescribeLogGroups"
        Effect = "Allow"
        Action = ["logs:DescribeLogGroups"]
        Resource = [
          "arn:aws:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:*"
        ]
      },
      {
        Sid    = "CloudWatchPutLogs"
        Effect = "Allow"
        Action = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = [
          "arn:aws:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/bedrock-agentcore/runtimes/*:log-stream:*"
        ]
      },
      # X-Ray — for distributed tracing (OTel sends traces here)
      {
        Sid    = "XRayTracing"
        Effect = "Allow"
        Action = [
          "xray:PutTraceSegments",
          "xray:PutTelemetryRecords",
          "xray:GetSamplingRules",
          "xray:GetSamplingTargets"
        ]
        Resource = ["*"]
      },
      # CloudWatch Metrics — for runtime health metrics
      {
        Sid      = "CloudWatchMetrics"
        Effect   = "Allow"
        Action   = ["cloudwatch:PutMetricData"]
        Resource = ["*"]
      },
      # S3 — runtime pulls the CodeZip deployment package from S3 at startup
      {
        Sid    = "S3ReadCodeZip"
        Effect = "Allow"
        Action = ["s3:GetObject"]
        Resource = [
          "${aws_s3_bucket.code.arn}/*"
        ]
      },
      {
        Sid    = "S3ListBucket"
        Effect = "Allow"
        Action = ["s3:ListBucket"]
        Resource = [aws_s3_bucket.code.arn]
      },
      # Secrets Manager — runtime fetches the OpenAI API key at startup
      {
        Sid    = "SecretsManagerReadApiKey"
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue"]
        Resource = [
          "arn:aws:secretsmanager:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:secret:${var.agent_name}/*"
        ]
      },
      # SSM Parameter Store — runtime fetches the OpenAI base URL at startup
      {
        Sid    = "SSMReadParameters"
        Effect = "Allow"
        Action = ["ssm:GetParameter"]
        Resource = [
          "arn:aws:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter/${var.agent_name}/*"
        ]
      }
    ]
  })
}
