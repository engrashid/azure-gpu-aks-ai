# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **Envoy Gateway (`v1.3.2`) + Kubernetes Gateway API:** new `gateway-config`
  Helm chart configuring `GatewayClass`, `EnvoyProxy`, `public-gateway` (bound to
  a Terraform-allocated static Public IP with HTTP->HTTPS 301 redirect and
  `cert-manager` Gateway HTTP-01 TLS), `internal-gateway` (`10.1.1.100` for
  private M2M traffic), `ReferenceGrant`, and native Entra ID OIDC `SecurityPolicy`
  in front of Open WebUI.
- **True 0–2 GPU scale-to-zero:** KEDA HTTP Add-on (`0.9.0`) `HTTPScaledObject`
  with a 660s cold-start buffer wakes `qwen-api` (and the T4 GPU node pool)
  from 0 pods on incoming chat or M2M requests, paired with lightweight
  Prometheus (`kube-prometheus-stack` `69.8.2`) scraping vLLM `/metrics` via
  `ServiceMonitor`.
- **Zero-touch GitOps `app-of-apps` chart & single-apply Layer 2:** Terraform
  pre-creates all workload namespaces, the `vllm-sa` Workload Identity
  ServiceAccount, Entra OIDC secret, and synced `qwen-api-key` secrets across
  `gpu-inference` and `ai-chat`, then injects live Layer 1/2 outputs directly
  into ArgoCD without manual YAML edits.
- **Private ACR image mirroring (`scripts/mirror-images.sh`):** server-side
  `az acr import` script mirroring all pinned platform and workload images into
  Layer 1 ACR Premium, pulled over `pe-acr` (`privatelink.azurecr.io`).
- vLLM API-key authentication (`qwen-api-key`) shared automatically between vLLM
  and Open WebUI, plus exposed as a sensitive Terraform output for M2M consumers.

### Changed

- **Keyless Azure Storage:** disabled `shared_access_key_enabled` on all Layer 1
  storage accounts; `scripts/upload-model.sh` now uses Entra ID OAuth
  (`--auth-mode login`) and `qwen-api` mounts BlobFuse2 purely via Workload
  Identity tokens (`storage_profile.blob_driver_enabled = true` added to AKS).
- **Collision-free naming:** added `random_string` suffixes for ACR and model
  storage plus optional `unique_suffix` for `tfstate` storage.
- **Azure Firewall lockdown:** removed wildcard public CDN/storage egress rules
  (`*.amazonaws.com`, `*.cloudfront.net`, `*.r2.cloudflarestorage.com`,
  `*.blob.core.windows.net`, `huggingface.co`, `pypi.org`, `nvcr.io`, `quay.io`).
- Upgraded the inference model to Qwen3-8B (AWQ) on vLLM `v0.8.5` and fixed
  `qwen-api` NetworkPolicy `privateEndpointCIDR` to `10.1.3.0/24`.

### Removed

- Retired `ingress-nginx`, Azure Application Gateway (`Standard_v2`) + AGIC
  add-on, `nginx-bridge`, `oauth2-proxy`, public `argocd-ingress`, and static
  `azure-blob-csi-secret` storage-key handling.

## [0.1.0] - 2026-11-09

First tagged release of the public reference platform.

### Added

- Two-layer Terraform: `layer1-persistent` and `layer2-ephemeral`.
- ArgoCD app-of-apps with `platform` and `workloads` AppProjects.
- In-repo Helm charts `qwen-api` and `open-webui`.
- Runbooks, helper scripts, CI pipeline, and community health files.

### Changed

- Provider versions are pinned with committed multi-platform `.terraform.lock.hcl`
  files for each root module.

[Unreleased]: https://github.com/engrashid/azure-gpu-aks-ai/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/engrashid/azure-gpu-aks-ai/releases/tag/v0.1.0
