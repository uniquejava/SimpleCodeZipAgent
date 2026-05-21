#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# build.sh — packages the Python agent for deployment as a CodeZip artifact.
#
# Called automatically by `terraform apply` via null_resource.build.
# Can also be run manually: bash terraform/build.sh
#
# Environment variables (set by Terraform provisioner, or use defaults):
#   APP_DIR   — path to app/SimpleCodeZipAgent  (default: ../app/SimpleCodeZipAgent)
#   BUILD_DIR — output directory                (default: terraform/.build)
#   ZIP_PATH  — final zip file path             (default: BUILD_DIR/deployment.zip)
#
# Requirements on the build machine:
#   - uv  (https://docs.astral.sh/uv/)
#   - pip (pip3)
#
# The output zip contains linux/arm64 binary wheels + source files.
# AgentCore CodeZip runs on linux/arm64; cross-compiling works because pip
# can fetch platform-specific wheels without actually running them locally.
# If a package has no arm64 binary wheel, the build will fail with a clear
# error — install Docker and switch to the Docker approach shown below.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

APP_DIR="${APP_DIR:-$(cd "${SCRIPT_DIR}/../app/SimpleCodeZipAgent" && pwd)}"
BUILD_DIR="${BUILD_DIR:-${SCRIPT_DIR}/.build}"
ZIP_PATH="${ZIP_PATH:-${BUILD_DIR}/deployment.zip}"
DEPS_DIR="${BUILD_DIR}/deps"
REQS_FILE="${BUILD_DIR}/requirements.txt"

echo "==> Building CodeZip deployment package"
echo "    APP_DIR:   ${APP_DIR}"
echo "    BUILD_DIR: ${BUILD_DIR}"
echo "    ZIP_PATH:  ${ZIP_PATH}"

# ── 1. Clean previous build ───────────────────────────────────────────────────
rm -rf "${DEPS_DIR}"
mkdir -p "${DEPS_DIR}"

# ── 2. Export pinned requirements from uv.lock ────────────────────────────────
echo "==> Exporting requirements from uv.lock..."
(cd "${APP_DIR}" && uv export --no-dev --no-hashes --format requirements-txt -o "${REQS_FILE}")

# ── 3. Install linux/arm64 binary wheels ──────────────────────────────────────
# AgentCore CodeZip runtime is linux/arm64. Specifying --platform lets pip
# download the correct ABI wheels without needing to run them locally.
#
# If this step fails with "no matching distribution" for a package, that package
# has no pre-built arm64 wheel. Use the Docker alternative below instead.
echo "==> Installing linux/arm64 wheels..."
(cd "${APP_DIR}" && uv pip install \
  --quiet \
  --python-platform aarch64-manylinux_2_28 \
  --python-version 3.13 \
  --only-binary=:all: \
  --target "${DEPS_DIR}" \
  -r "${REQS_FILE}")

# ── (Alternative) Docker-based build ──────────────────────────────────────────
# Uncomment this block and comment out step 3 above if any package lacks an
# arm64 wheel. Docker compiles from source natively on linux/arm64.
#
# echo "==> Installing via Docker (linux/arm64)..."
# docker run --rm \
#   --platform linux/arm64 \
#   -v "${APP_DIR}:/src:ro" \
#   -v "${DEPS_DIR}:/deps" \
#   -v "${REQS_FILE}:/requirements.txt:ro" \
#   python:3.13-slim \
#   bash -c "pip install --quiet --target /deps -r /requirements.txt && pip install --quiet uv && uv pip install --quiet --target /deps -r /requirements.txt"

# ── 4. Copy source files ──────────────────────────────────────────────────────
echo "==> Copying source files..."
cp "${APP_DIR}/main.py"       "${DEPS_DIR}/"
cp -r "${APP_DIR}/model"      "${DEPS_DIR}/"
cp -r "${APP_DIR}/mcp_client" "${DEPS_DIR}/"

# ── 5. Create deployment zip ──────────────────────────────────────────────────
rm -f "${ZIP_PATH}"
echo "==> Creating ${ZIP_PATH}..."
(cd "${DEPS_DIR}" && zip -qr "${ZIP_PATH}" .)

echo "==> Done. Package size: $(du -sh "${ZIP_PATH}" | cut -f1)"
