# Private LLM Inference Platform on Azure AKS (GPU)

[![CI](https://github.com/engrashid/azure-gpu-aks-ai/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/engrashid/azure-gpu-aks-ai/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/engrashid/azure-gpu-aks-ai)](https://github.com/engrashid/azure-gpu-aks-ai/releases)
[![License: Apache-2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

A production-ready, spin-and-ready self-hosted LLM platform on Azure Kubernetes Service: **Qwen3-8B (AWQ) served by vLLM on NVIDIA T4 GPUs**, fronted by an **Envoy Gateway (Gateway API)** edge with native **Entra ID OIDC**, **true 0–2 GPU scale-to-zero** via **KEDA HTTP Add-on + Prometheus**, keyless **Workload Identity** storage mounts, private **ACR Premium** image mirroring, and zero-wildcard-CDN **Azure Firewall** egress lockdown.

> Built for running private AI inference in regulated environments: identity-first access, zero shared storage keys, private endpoints for ACR/Key Vault/Blob, policy-scanned IaC, and \$0 idle GPU compute.

---

## Architecture

![Architecture diagram](docs/images/architecture.png)

Editable source: [`docs/images/architecture.drawio`](docs/images/architecture.drawio) (open in [diagrams.net](https://app.diagrams.net)). Design details: [docs/architecture.md](docs/architecture.md).

## What's in it

| Area | Implementation |
|---|---|
| **GPU inference** | vLLM `v0.8.5` (OpenAI-compatible API) serving Qwen3-8B, AWQ 4-bit (~5 GiB) on a single T4 (16 GiB). Dedicated GPU node pool with `nvidia.com/gpu` taint and **0–2 node** autoscaling. |
| **Gateway API & SSO** | **Envoy Gateway `v1.3.2`** (`Gateway`, `HTTPRoute`, `SecurityPolicy`, `BackendTrafficPolicy`) replacing retired `ingress-nginx`, Application Gateway/AGIC, and `oauth2-proxy`. Public listener enforces **Entra ID OIDC** + Let's Encrypt TLS (`cert-manager` Gateway HTTP-01); private internal LB (`10.1.1.100`) serves Bearer-authenticated M2M API traffic. |
| **True 0–2 scale-to-zero** | **KEDA HTTP Add-on** (`HTTPScaledObject`, 660s cold-start buffer) wakes vLLM `0 -> 1` on demand (so idle GPU cost drops to **\$0**) and scales `1 -> 2` on concurrent streaming load; **Prometheus** scrapes vLLM `/metrics` (`ServiceMonitor`) for queue depth and KV-cache telemetry. |
| **Keyless storage & ACR** | Shared access keys are disabled (`shared_access_key_enabled = false`) on all storage accounts. BlobFuse2 mounts model weights over Private Endpoint using **Workload Identity** OAuth tokens. All container images are mirrored into **ACR Premium** (`scripts/mirror-images.sh`) and pulled privately over `pe-acr`. |
| **Zero-touch GitOps** | Single-apply Layer 2 installs ArgoCD and injects live cluster outputs (ACR, storage, Workload Identity IDs, domain, Entra OIDC IDs) into an `app-of-apps` Helm chart — **zero manual edits** to `gitops/` YAML files across forks or subscriptions. |
| **Network security** | Hub-spoke VNets, `outbound_type = userDefinedRouting` through **Azure Firewall** with wildcard public cloud-storage CDNs (`*.amazonaws.com`, `*.cloudfront.net`, `*.r2.cloudflarestorage.com`) removed. Private Endpoints + Private DNS for ACR, Key Vault, and Blob Storage (`10.1.3.0/24`). Calico NetworkPolicies and PDBs on inference pods. |
| **IaC quality** | CI on every PR: `terraform fmt`/`validate`, TFLint, Checkov, Helm lint/template across all 4 charts, yamllint, markdownlint, offline link check, and gitleaks. |

## Two-layer Terraform: why

| Layer | Contents | Lifecycle |
|---|---|---|
| `terraform/layer1-persistent` | Remote state, ACR Premium, Key Vault, keyless model-weights storage, vLLM managed identity, Entra groups | Created once, rarely changes |
| `terraform/layer2-ephemeral` | Hub-spoke network, Azure Firewall, Private Endpoints (ACR/KV/Blob), Gateway static IP, AKS + 0–2 GPU pool, monitoring, namespaces/secrets, ArgoCD | **Destroy when idle, recreate in a single apply** |

## Repository layout

```
terraform/
  layer1-persistent/   # state backend bootstrap, ACR Premium, KV, keyless storage, identity, groups
  layer2-ephemeral/    # networking, firewall, PEs, AKS, monitoring, workload-secrets, argocd
gitops/
  bootstrap/           # ArgoCD install values + zero-touch root Application
  projects/            # AppProjects (platform / workloads)
  charts/              # app-of-apps, gateway-config, qwen-api, open-webui
  envs/dev/            # per-environment Helm values
scripts/               # upload-model.sh, mirror-images.sh, ArgoCD helpers, validate-and-test.sh
docs/                  # architecture, cost, prerequisites, operational runbooks
.github/               # CI workflow, Dependabot, issue/PR templates, CODEOWNERS
```

## Documentation

| Doc | What it covers |
|---|---|
| [Architecture](docs/architecture.md) | Layers, Gateway API, network, compute, identity, GitOps and 0–2 scaling design |
| [Prerequisites](docs/prerequisites.md) | Azure permissions, GPU quota, DNS and local tools |
| [Cost](docs/cost.md) | Billable SKUs and how to estimate cost for your region |
| [GPU stack bootstrap](docs/runbooks/gpu-stack-bootstrap.md) | End-to-end spin-up sequence |
| [Qwen deployment](docs/runbooks/qwen-deployment.md) | Model upload, scale-to-zero behavior, and M2M API usage |
| [ArgoCD bootstrap](docs/runbooks/argocd-bootstrap.md) | Inspecting, syncing, and importing ArgoCD |
| [Entra ID OIDC setup](docs/runbooks/entra-oidc-setup.md) | App registration for Envoy Gateway `SecurityPolicy` |
| [vLLM troubleshooting](docs/runbooks/vllm-troubleshooting.md) | Common failures and fixes |
| [Changelog](CHANGELOG.md) | Release history |

## Spin-up in 4 steps

Check the [prerequisites](docs/prerequisites.md) first (especially `Standard_NC4as_T4_v3` GPU quota) and create the Entra ID app registration per [docs/runbooks/entra-oidc-setup.md](docs/runbooks/entra-oidc-setup.md).

1. **Layer 1** – bootstrap remote state, then `terraform apply` in `terraform/layer1-persistent`.
2. **Seed Layer 1 assets** – run `bash scripts/upload-model.sh` (keyless Entra OAuth upload) and `bash scripts/mirror-images.sh` (server-side `az acr import` into ACR Premium).
3. **Layer 2 (single apply)** – copy `terraform.tfvars.example` -> `terraform.tfvars`, fill in IDs, your IP, `public_domain`, and `gitops_repo_url`, then run `terraform apply` in `terraform/layer2-ephemeral`.
4. **Point DNS & chat** – point `chat.<public_domain>` to `terraform output -raw gateway_public_ip`. ArgoCD reconciles Envoy Gateway, TLS certs, KEDA HTTP Add-on, Open WebUI, and Qwen3-8B automatically.

Detailed walkthrough: [`docs/runbooks/gpu-stack-bootstrap.md`](docs/runbooks/gpu-stack-bootstrap.md) and [`docs/runbooks/qwen-deployment.md`](docs/runbooks/qwen-deployment.md).

## Roadmap

- [x] Gateway API migration (Envoy Gateway replacing retired `ingress-nginx`, AGIC, and `oauth2-proxy`)
- [x] HTTP-based KEDA trigger (`HTTPScaledObject`) + Prometheus vLLM metrics for true 0–2 GPU scale-to-zero
- [x] Keyless BlobFuse2 Workload Identity + ACR Premium Private Endpoint image mirroring
- [x] CI pipeline: `terraform validate`, TFLint, Checkov, and Helm lint across all charts
- [ ] Pre-built Managed Grafana dashboard JSON for vLLM token throughput & TTFT
- [ ] Azure Policy / Kyverno guardrails (allowed GPU SKUs, required labels)

## Contributing

Start with [CONTRIBUTING.md](CONTRIBUTING.md) (`make validate`, Conventional Commits, PR process). Please follow the [Code of Conduct](CODE_OF_CONDUCT.md) and report security issues privately per [SECURITY.md](SECURITY.md). AI coding agents should read [AGENTS.md](AGENTS.md).

## License

Licensed under the [Apache License 2.0](LICENSE). Copyright 2026 Md Harunur Rashid.
