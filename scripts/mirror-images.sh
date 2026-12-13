#!/usr/bin/env bash
# =============================================================================
# Mirror Pinned Platform & Workload Images into Layer 1 Private ACR
#
# Uses server-side `az acr import` (no local Docker daemon required) so AKS
# pulls 100% of container images privately over `pe-acr` (`privatelink.azurecr.io`)
# with zero wildcard CDN / public registry holes on Azure Firewall.
#
# Usage:
#   AZURE_SUBSCRIPTION_ID=<sub-id> bash scripts/mirror-images.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAYER1_DIR="${LAYER1_DIR:-${SCRIPT_DIR}/../terraform/layer1-persistent}"

SUBSCRIPTION="${AZURE_SUBSCRIPTION_ID:-$(az account show --query id -o tsv 2>/dev/null || true)}"
[[ -n "${SUBSCRIPTION}" ]] || { echo "ERROR: Set AZURE_SUBSCRIPTION_ID or run az login" >&2; exit 1; }

ACR_NAME="${ACR_NAME:-$(terraform -chdir="${LAYER1_DIR}" output -raw acr_name 2>/dev/null || true)}"
[[ -n "${ACR_NAME}" ]] || { echo "ERROR: Could not read acr_name from ${LAYER1_DIR} outputs. Set ACR_NAME explicitly." >&2; exit 1; }

ARGOCD_CHART_VERSION="${ARGOCD_CHART_VERSION:-9.5.2}"
if command -v helm >/dev/null 2>&1; then
  helm repo add argo https://argoproj.github.io/argo-helm --force-update >/dev/null 2>&1 || true
  ARGOCD_APP_TAG="$(helm show chart argo/argo-cd --version "${ARGOCD_CHART_VERSION}" 2>/dev/null | awk '/^appVersion:/ {gsub(/"/, "", $2); print $2}' || true)"
fi
ARGOCD_APP_TAG="${ARGOCD_APP_TAG:-v3.0.6}"

# Format: "<upstream-source>|<target-repo:tag>"
IMAGES=(
  "docker.io/vllm/vllm-openai:v0.8.5|vllm/vllm-openai:v0.8.5"
  "ghcr.io/open-webui/open-webui:v0.6.5|open-webui/open-webui:v0.6.5"
  "quay.io/argoproj/argocd:${ARGOCD_APP_TAG}|argoproj/argocd:${ARGOCD_APP_TAG}"
  "docker.io/library/redis:8.2.3-alpine|library/redis:8.2.3-alpine"
  "docker.io/envoyproxy/gateway:v1.3.2|envoyproxy/gateway:v1.3.2"
  "docker.io/envoyproxy/envoy:distroless-v1.33.2|envoyproxy/envoy:distroless-v1.33.2"
  "quay.io/jetstack/cert-manager-controller:v1.16.3|jetstack/cert-manager-controller:v1.16.3"
  "quay.io/jetstack/cert-manager-webhook:v1.16.3|jetstack/cert-manager-webhook:v1.16.3"
  "quay.io/jetstack/cert-manager-cainjector:v1.16.3|jetstack/cert-manager-cainjector:v1.16.3"
  "quay.io/jetstack/cert-manager-acmesolver:v1.16.3|jetstack/cert-manager-acmesolver:v1.16.3"
  "quay.io/jetstack/cert-manager-startupapicheck:v1.16.3|jetstack/cert-manager-startupapicheck:v1.16.3"
  "quay.io/prometheus-operator/prometheus-operator:v0.80.1|prometheus-operator/prometheus-operator:v0.80.1"
  "quay.io/prometheus-operator/prometheus-config-reloader:v0.80.1|prometheus-operator/prometheus-config-reloader:v0.80.1"
  "quay.io/prometheus/prometheus:v3.2.1|prometheus/prometheus:v3.2.1"
  "ghcr.io/kedacore/keda:2.15.1|kedacore/keda:2.15.1"
  "ghcr.io/kedacore/keda-metrics-apiserver:2.15.1|kedacore/keda-metrics-apiserver:2.15.1"
  "ghcr.io/kedacore/keda-admission-webhooks:2.15.1|kedacore/keda-admission-webhooks:2.15.1"
  "ghcr.io/kedacore/http-add-on-operator:0.9.0|kedacore/http-add-on-operator:0.9.0"
  "ghcr.io/kedacore/http-add-on-interceptor:0.9.0|kedacore/http-add-on-interceptor:0.9.0"
  "ghcr.io/kedacore/http-add-on-scaler:0.9.0|kedacore/http-add-on-scaler:0.9.0"
  "nvcr.io/nvidia/k8s-device-plugin:v0.17.0|nvidia/k8s-device-plugin:v0.17.0"
)

echo "━━━ Mirroring ${#IMAGES[@]} pinned images into ${ACR_NAME}.azurecr.io ━━━"

for entry in "${IMAGES[@]}"; do
  src="${entry%%|*}"
  dst="${entry##*|}"
  echo "[IMPORT] ${src} -> ${ACR_NAME}.azurecr.io/${dst}"
  az acr import \
    --subscription "${SUBSCRIPTION}" \
    --name "${ACR_NAME}" \
    --source "${src}" \
    --image "${dst}" \
    --force
done

echo "━━━ All images mirrored into ${ACR_NAME}.azurecr.io ━━━"
