#!/usr/bin/env bash
# =============================================================================
# Upload Qwen3-8B-AWQ model weights to Azure Blob Storage (Keyless Entra ID Auth)
#
# Downloads the model from Hugging Face and uploads it to the `model-weights`
# container in the Layer 1 storage account using Entra ID OAuth (`--auth-mode login`).
# Storage account name and resource group are read automatically from Layer 1
# Terraform outputs (with optional env-var overrides).
#
# Usage:
#   AZURE_SUBSCRIPTION_ID=<sub-id> bash scripts/upload-model.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAYER1_DIR="${LAYER1_DIR:-${SCRIPT_DIR}/../terraform/layer1-persistent}"

HF_MODEL_ID="Qwen/Qwen3-8B-AWQ"
BLOB_SUBPATH="qwen3-8b-awq"
CONTAINER="model-weights"

SUBSCRIPTION="${AZURE_SUBSCRIPTION_ID:-$(az account show --query id -o tsv 2>/dev/null || true)}"
[[ -n "${SUBSCRIPTION}" ]] || { echo "ERROR: Set AZURE_SUBSCRIPTION_ID or run az login" >&2; exit 1; }

STORAGE_ACCOUNT="${STORAGE_ACCOUNT:-$(terraform -chdir="${LAYER1_DIR}" output -raw model_storage_account_name 2>/dev/null || true)}"
RESOURCE_GROUP="${RESOURCE_GROUP:-$(terraform -chdir="${LAYER1_DIR}" output -raw resource_group_name 2>/dev/null || true)}"

[[ -n "${STORAGE_ACCOUNT}" ]] || { echo "ERROR: Could not resolve STORAGE_ACCOUNT from Layer 1 outputs." >&2; exit 1; }
[[ -n "${RESOURCE_GROUP}" ]]  || { echo "ERROR: Could not resolve RESOURCE_GROUP from Layer 1 outputs." >&2; exit 1; }

LOCAL_MODEL_DIR="${LOCAL_MODEL_DIR:-/tmp/qwen-model}"
SKIP_DOWNLOAD="${SKIP_DOWNLOAD:-0}"

GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; RESET='\033[0m'
info()    { echo -e "${BLUE}[INFO ]${RESET} $*"; }
success() { echo -e "${GREEN}[PASS ]${RESET} $*"; }
warn()    { echo -e "${YELLOW}[WARN ]${RESET} $*"; }
die()     { echo -e "${RED}[FAIL ]${RESET} $*" >&2; exit 1; }

echo ""
echo "━━━ Qwen3-8B-AWQ Model Upload (Keyless Entra ID) ━━━"
echo ""

command -v az > /dev/null || die "az CLI not found."
az storage account show \
  --name "${STORAGE_ACCOUNT}" \
  --resource-group "${RESOURCE_GROUP}" \
  --subscription "${SUBSCRIPTION}" \
  --query "name" -o tsv > /dev/null \
  || die "Cannot reach storage account ${STORAGE_ACCOUNT} in ${RESOURCE_GROUP}."

success "Authenticated to ${STORAGE_ACCOUNT} (${RESOURCE_GROUP})."

if [[ "${SKIP_DOWNLOAD}" == "1" ]]; then
  info "SKIP_DOWNLOAD=1 — using existing local directory: ${LOCAL_MODEL_DIR}"
  [[ -d "${LOCAL_MODEL_DIR}" ]] || die "LOCAL_MODEL_DIR does not exist: ${LOCAL_MODEL_DIR}"
else
  info "Installing/upgrading huggingface_hub..."
  python3 -m pip install -q --upgrade huggingface_hub

  info "Downloading ${HF_MODEL_ID} -> ${LOCAL_MODEL_DIR} (~5 GiB)..."
  HF_TOKEN_VALUE="${HF_TOKEN:-}"
  python3 - "${HF_MODEL_ID}" "${LOCAL_MODEL_DIR}" "${HF_TOKEN_VALUE}" <<'PYEOF'
import sys
from huggingface_hub import snapshot_download

repo_id, local_dir, token = sys.argv[1], sys.argv[2], sys.argv[3]
kwargs = {
    "repo_id": repo_id,
    "local_dir": local_dir,
    "local_dir_use_symlinks": False,
    "ignore_patterns": ["*.msgpack", "*.h5", "flax_model*", "tf_model*", "rust_model*"],
}
if token:
    kwargs["token"] = token

path = snapshot_download(**kwargs)
print(f"Download complete: {path}", flush=True)
PYEOF
  success "Model downloaded to ${LOCAL_MODEL_DIR}"
fi

info "Uploading to ${STORAGE_ACCOUNT}/${CONTAINER}/${BLOB_SUBPATH}/ via Entra ID OAuth..."

if command -v azcopy > /dev/null 2>&1; then
  info "Using azcopy with user-delegation SAS (--as-user --auth-mode login)..."
  SAS_EXPIRY=$(date -u -v+2H '+%Y-%m-%dT%H:%MZ' 2>/dev/null || date -u -d '+2 hours' '+%Y-%m-%dT%H:%MZ')
  SAS_TOKEN=$(az storage container generate-sas \
    --account-name "${STORAGE_ACCOUNT}" \
    --name "${CONTAINER}" \
    --permissions rwl \
    --expiry "${SAS_EXPIRY}" \
    --auth-mode login \
    --as-user \
    --subscription "${SUBSCRIPTION}" \
    -o tsv)

  BLOB_URL="https://${STORAGE_ACCOUNT}.blob.core.windows.net/${CONTAINER}/${BLOB_SUBPATH}"
  azcopy copy \
    "${LOCAL_MODEL_DIR}/*" \
    "${BLOB_URL}?${SAS_TOKEN}" \
    --recursive=true \
    --overwrite=ifSourceNewer \
    --log-level=INFO \
    --block-size-mb=128
else
  warn "azcopy not found — falling back to az storage blob upload-batch (--auth-mode login)."
  az storage blob upload-batch \
    --account-name "${STORAGE_ACCOUNT}" \
    --auth-mode login \
    --subscription "${SUBSCRIPTION}" \
    --destination "${CONTAINER}/${BLOB_SUBPATH}" \
    --source "${LOCAL_MODEL_DIR}" \
    --overwrite true \
    --output table
fi

info "Verifying upload via Entra ID OAuth..."
BLOB_COUNT=$(az storage blob list \
  --account-name "${STORAGE_ACCOUNT}" \
  --auth-mode login \
  --subscription "${SUBSCRIPTION}" \
  --container-name "${CONTAINER}" \
  --prefix "${BLOB_SUBPATH}/" \
  --query "length(@)" \
  -o tsv)

[[ "${BLOB_COUNT}" -gt 0 ]] || die "Upload verification failed — 0 blobs found."
success "Upload verified: ${BLOB_COUNT} blobs at ${STORAGE_ACCOUNT}/${CONTAINER}/${BLOB_SUBPATH}/"
