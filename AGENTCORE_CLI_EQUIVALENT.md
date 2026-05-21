# AgentCore CLI — Equivalents for Terraform-Deployed Projects

Commands that depend on `agentcore/.cli/deployed-state.json` (populated only by `agentcore deploy`) fail
with *"No deployed targets found"* when the runtime was deployed via Terraform.
This document lists verified working alternatives for each command.

---

## `agentcore dev` — Run agent locally with hot-reload

**Status: Works as-is.**

```bash
agentcore dev
```

Opens a web chat UI at `http://localhost:3000`. Hot-reloads on code changes.

`agentcore/.env.local` must contain:
```
LLM_PROVIDER=openai
OPENAI_BASE_URL=https://...
OPENAI_API_KEY=sk-...
OPENAI_MODEL=gpt-4.1
AWS_REGION=ap-northeast-1
```

**Alternative — plain uvicorn (no web UI, same hot-reload):**

```bash
cd app/SimpleCodeZipAgent
export OPENAI_API_KEY=sk-...
export OPENAI_BASE_URL=https://...
export OPENAI_MODEL=gpt-4.1

uv run uvicorn main:app --reload --port 8080
```

> `app.run()` in `main.py` passes a live object to uvicorn, which is incompatible with `--reload`.
> Use the string-based `main:app` form shown above.

---

## `agentcore invoke` — Invoke agent

### Local (with `agentcore dev` running)

Use the web chat UI at `http://localhost:3000`, or curl the uvicorn server:

```bash
curl -s -X POST http://localhost:8080/invocations \
  -H "Content-Type: application/json" \
  -d '{"prompt": "What is 7 * 6?"}' | jq
```

### Deployed — `agentcore invoke` broken for Terraform runtimes

```
Error: No deployed targets found. Run `agentcore deploy` first.
```

**Verified alternative — AWS CLI:**

```bash
# 1. Get the runtime ARN from Terraform
RUNTIME_ARN=$(cd terraform && terraform output -raw agent_runtime_arn)

# 2. Write the payload to a file (the CLI requires fileb:// for blob params)
echo '{"prompt": "What is 7 * 6?"}' > /tmp/payload.json

# 3. Invoke
aws bedrock-agentcore invoke-agent-runtime \
  --agent-runtime-arn "$RUNTIME_ARN" \
  --payload fileb:///tmp/payload.json \
  --content-type "application/json" \
  --accept "application/json" \
  --region ap-northeast-1 \
  /tmp/response.json

cat /tmp/response.json
# {"result": "7 * 6 = 42."}
```

> Verified: HTTP 200, correct response. The `--payload` flag requires `fileb://` (binary file reference);
> passing a JSON string inline causes *"Invalid base64"*.

> **Why not `agentcore import runtime`?**
> Despite its name, `agentcore import runtime` still runs a full CDK deployment — it copies your code,
> adds a new entry to `agentcore.json`, and creates new AWS resources. It does not just register an
> existing runtime. The AWS CLI approach above is the reliable path when using Terraform.

---

## `agentcore logs` — View agent logs

**Status: Broken for Terraform runtimes** — returns *"No deployed targets found"*.

**Verified alternative — AWS CLI CloudWatch Logs:**

```bash
# Log group pattern: /aws/bedrock-agentcore/runtimes/<runtime-id>-DEFAULT
RUNTIME_ID=$(cd terraform && terraform output -raw agent_runtime_id)
LOG_GROUP="/aws/bedrock-agentcore/runtimes/${RUNTIME_ID}-DEFAULT"

# Tail live (follows new log lines)
aws logs tail "$LOG_GROUP" --follow --format short --region ap-northeast-1

# Last 30 minutes, no follow
aws logs tail "$LOG_GROUP" --since 30m --format short --region ap-northeast-1

# Filter for errors only
aws logs tail "$LOG_GROUP" --since 1h --format short --region ap-northeast-1 \
  | grep -i "error\|exception\|traceback"
```

The log group contains two log streams:
- `2026/05/21/[session-id]...` — readable Python logger output (INFO/WARN/ERROR)
- `otel-rt-logs` — raw OTEL JSON (very noisy; useful for trace correlation)

To suppress the OTEL JSON stream and see only clean app logs, filter by stream prefix:

```bash
aws logs tail "$LOG_GROUP" \
  --log-stream-name-prefix "2026/" \
  --since 30m --format short --region ap-northeast-1
```

---

## `agentcore traces` — View distributed traces

**Status: Broken for Terraform runtimes** — returns *"No deployed targets found"*.

Traces are **not** forwarded to X-Ray. They are embedded as OTEL JSON in the `otel-rt-logs` CloudWatch
log stream. Each log line in that stream has a `traceId` field.

**Verified alternative — CloudWatch Logs Insights:**

```bash
RUNTIME_ID=$(cd terraform && terraform output -raw agent_runtime_id)
LOG_GROUP="/aws/bedrock-agentcore/runtimes/${RUNTIME_ID}-DEFAULT"

# 1. Start a Logs Insights query
QUERY_ID=$(aws logs start-query \
  --log-group-name "$LOG_GROUP" \
  --start-time $(date -v-1H +%s) \
  --end-time $(date +%s) \
  --query-string 'filter @logStream = "otel-rt-logs"
    | fields @timestamp, traceId, severityText, body
    | filter traceId != ""
    | sort @timestamp desc
    | limit 20' \
  --region ap-northeast-1 \
  --query queryId --output text)

# 2. Wait a few seconds, then fetch results
sleep 4
aws logs get-query-results --query-id "$QUERY_ID" --region ap-northeast-1 \
  | python3 -c "
import json, sys
d = json.load(sys.stdin)
print('Status:', d['status'])
for r in d.get('results', []):
    row = {f['field']: f['value'] for f in r}
    print(row.get('@timestamp',''), row.get('traceId','')[:16]+'...', row.get('severityText',''), row.get('body','')[:80])
"
```

To deep-dive a single trace, filter by its `traceId`:

```bash
TRACE_ID="6a0f05c260006e8e51a6d319586bd20e"   # from the output above

QUERY_ID=$(aws logs start-query \
  --log-group-name "$LOG_GROUP" \
  --start-time $(date -v-1H +%s) \
  --end-time $(date +%s) \
  --query-string "filter @logStream = \"otel-rt-logs\" | filter traceId = \"${TRACE_ID}\" | fields @timestamp, severityText, body | sort @timestamp asc" \
  --region ap-northeast-1 \
  --query queryId --output text)
sleep 4
aws logs get-query-results --query-id "$QUERY_ID" --region ap-northeast-1
```

---

## `agentcore status` — Show deployment status

**Status: Works with `--runtime-id` flag.**

```bash
RUNTIME_ID=$(cd terraform && terraform output -raw agent_runtime_id)
agentcore status --runtime-id "$RUNTIME_ID"
# Output: {"success":true, "runtimeStatus":"READY", ...}
```

**Alternative — AWS CLI:**

```bash
# List all runtimes
aws bedrock-agentcore-control list-agent-runtimes --region ap-northeast-1

# Get specific runtime
RUNTIME_ID=$(cd terraform && terraform output -raw agent_runtime_id)
aws bedrock-agentcore-control get-agent-runtime \
  --agent-runtime-id "$RUNTIME_ID" \
  --region ap-northeast-1

# List runtime endpoints
aws bedrock-agentcore-control list-agent-runtime-endpoints \
  --agent-runtime-id "$RUNTIME_ID" \
  --region ap-northeast-1
```

---

## `agentcore validate` — Validate configuration

**Status: Works as-is.** Validates `agentcore/agentcore.json` against the schema locally.

```bash
agentcore validate
# Valid
```

---

## `agentcore package` — Package agent artifacts

**Status: Works as-is.** Builds the zip locally without deploying.

```bash
agentcore package --runtime SimpleCodeZipAgent
# ✓ SimpleCodeZipAgent: agentcore/SimpleCodeZipAgent.zip (49 MB)
```

**Alternative — Terraform build script directly:**

```bash
cd terraform
bash build.sh    # produces the same zip that Terraform uploads to S3
```

---

## `agentcore deploy` — Deploy to AWS

**Status: Not used — this project uses Terraform.**

```bash
cd terraform
terraform apply
```

See README.md for full deploy steps.

---

## `agentcore pause` / `agentcore resume`

These commands only apply to **online eval configs** and **A/B tests**, not to runtimes themselves.
If you have neither, these are irrelevant.

There is no concept of "pausing" a Bedrock AgentCore runtime — the runtime is serverless and only
runs when invoked. To effectively take a runtime offline, delete it:

```bash
cd terraform
terraform destroy   # tears down everything

# Or just delete the runtime resource from the Terraform state and re-apply
```

---

## `agentcore eval` / `agentcore run`

Not covered — requires online eval configs defined in `agentcore.json` and relies on `agentcore deploy`.
No Terraform equivalent exists yet.

---

## Quick Reference

| Command | Status | Alternative |
|---|---|---|
| `agentcore dev` | ✅ Works | `uv run uvicorn main:app --reload --port 8080` |
| `agentcore invoke` (local) | ✅ Works via dev UI | `curl localhost:8080/invocations` |
| `agentcore invoke` (deployed) | ❌ Needs deploy state | `aws bedrock-agentcore invoke-agent-runtime` |
| `agentcore logs` | ❌ Needs deploy state | `aws logs tail /aws/bedrock-agentcore/runtimes/<id>-DEFAULT` |
| `agentcore traces` | ❌ Needs deploy state | CloudWatch Logs Insights on `otel-rt-logs` stream |
| `agentcore status` | ✅ Works with `--runtime-id` | `aws bedrock-agentcore-control get-agent-runtime` |
| `agentcore validate` | ✅ Works | — |
| `agentcore package` | ✅ Works | `terraform/build.sh` |
| `agentcore deploy` | N/A | `terraform apply` |
| `agentcore pause/resume` | N/A (runtime-irrelevant) | `terraform destroy` to remove |
