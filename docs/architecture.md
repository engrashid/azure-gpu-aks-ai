# Architecture

This document describes how the platform is put together and why.

![Architecture diagram](images/architecture.png)

The diagram source is [`images/architecture.drawio`](images/architecture.drawio);
edit it in [diagrams.net](https://app.diagrams.net).

## Goals

- **Private inference:** the model runs inside your subscription; all container
  images and model weights stay on private endpoints (`10.1.3.0/24`).
- **Identity first:** every human and workload authenticates with Entra ID —
  shared storage keys are disabled across the stack (`shared_access_key_enabled = false`).
- **True \$0 idle GPU cost:** KEDA HTTP Add-on scales vLLM pods `0 -> 2` on
  demand while AKS scales the T4 GPU node pool `0 -> 2`, and Layer 2 can be
  destroyed completely when idle without losing Layer 1 assets.
- **Zero-touch spin-up:** single-apply Layer 2 injects live cluster outputs into
  ArgoCD so `gitops/` requires zero manual file edits across forks or tenants.

## Layers

| Layer | Path | Lifecycle | Contents |
|---|---|---|---|
| Bootstrap | `terraform/layer1-persistent/bootstrap` | Once, local state | Resource group + keyless remote-state storage account & containers |
| Layer 1 – persistent | `terraform/layer1-persistent` | Long-lived | ACR (Premium, dedicated data endpoints), Key Vault (RBAC), keyless model-weights storage, vLLM managed identity, Entra security groups |
| Layer 2 – ephemeral | `terraform/layer2-ephemeral` | Destroy when idle | Hub/spoke VNets, Azure Firewall (Basic), Private Endpoints + Private DNS (ACR, KV, Blob), static Gateway Public IP, AKS (Blob CSI + Workload Identity + 0–2 GPU pool), Log Analytics, Managed Grafana, namespaces/SA/secrets, ArgoCD |
| GitOps | `gitops/` | Reconciled by ArgoCD | AppProjects, `app-of-apps`, `gateway-config`, `qwen-api`, `open-webui`, env values |

## Network & Gateway API

```mermaid
flowchart LR
  internet([Internet]) -->|80/443| gw["Envoy Gateway<br/>Public LB (pip-gw)"]
  m2m([VNet / Tailscale]) -->|80/443| igw["Envoy Gateway<br/>Internal LB (10.1.1.100)"]
  subgraph hub[Hub VNet]
    fw["Azure Firewall Basic<br/>Strict control-plane FQDNs"]
  end
  subgraph spoke[Spoke VNet]
    gw
    igw
    aks["AKS nodes<br/>Azure CNI Overlay"]
    pe["Private endpoints (10.1.3.0/24)<br/>ACR · Key Vault · Blob Storage"]
  end
  gw -->|Entra OIDC SecurityPolicy| aks
  igw -->|Bearer API key + KEDA wake| aks
  aks -->|UDR 0.0.0.0/0| fw -->|control-plane FQDNs| internet
  aks -->|VnetLocal| pe
  hub <-->|peering| spoke
```

- **Gateway API edge:** Envoy Gateway replaces retired `ingress-nginx`,
  Application Gateway/AGIC, and `oauth2-proxy`. `public-gateway` binds the
  pre-allocated static Public IP (`pip-gw-*`), redirects HTTP->HTTPS, terminates
  Let's Encrypt TLS (`cert-manager` Gateway HTTP-01 solver), and enforces
  Entra ID OIDC via `SecurityPolicy`. `internal-gateway` (`10.1.1.100`) exposes
  the OpenAI-compatible vLLM endpoint privately to VNet/Tailscale M2M clients.
- **Locked-down egress:** `outbound_type = userDefinedRouting` routes `0.0.0.0/0`
  through Azure Firewall. Because images and weights travel over Private
  Endpoints, no wildcard public CDN holes (`*.amazonaws.com`, `*.cloudfront.net`,
  `*.r2.cloudflarestorage.com`) exist on the firewall.
- **Private data plane:** ACR Premium, Key Vault, and model Blob Storage sit on
  `pe-subnet` (`10.1.3.0/24`) with a `VnetLocal` route bypassing firewall SNAT.

## Compute

| Pool | VM size | Scaling | Purpose |
|---|---|---|---|
| system | Standard_D2s_v3 | 2 nodes | System add-ons (`CriticalAddonsOnly`) |
| user | Standard_D2s_v3 | autoscale 1–3 | Envoy Gateway, ArgoCD, cert-manager, KEDA, Prometheus, Open WebUI |
| gpu | Standard_NC4as_T4_v3 (1× T4 16 GiB) | autoscale **0–2** | vLLM only (`nvidia.com/gpu` taint, `gpu-type: nvidia-t4` label) |

## Identity and access

- **Cluster access:** Entra ID AKS RBAC (`local_account_disabled = true`).
- **Chat UI SSO:** Envoy Gateway `SecurityPolicy` OIDC against Entra ID. See
  [entra-oidc-setup.md](runbooks/entra-oidc-setup.md).
- **In-cluster & M2M API auth:** Terraform generates a 48-char `qwen-api-key`
  and syncs it to both `gpu-inference` (`VLLM_API_KEY`) and `ai-chat`
  (`OPENAI_API_KEY`).
- **Workload -> Azure:** AKS Workload Identity (`vllm-sa` federated to the Layer 1
  user-assigned managed identity) mounts BlobFuse2 weights and accesses Key Vault
  with zero static Azure keys.

## Delivery (Zero-Touch GitOps)

1. Layer 2 pre-creates namespaces, `vllm-sa`, secrets, and ArgoCD, then applies
   `gitops/bootstrap/root-app.yaml` (`platform-bootstrap`) populated with live
   Terraform outputs.
2. `gitops/charts/app-of-apps` renders child `Application`s across waves `-1`
   through `3`: `envoy-gateway` -> `cert-manager` -> `prometheus`, `keda`,
   `nvidia-device-plugin` -> `keda-http-addon`, `gateway-config` -> `qwen-api`,
   `open-webui`.

## Scaling (True 0–2 Scale-to-Zero)

- **Cold wake (`0 -> 1`):** Open WebUI and `internal-gateway` route inference
  calls through the KEDA HTTP Add-on interceptor (`660s` timeout), holding the
  request while KEDA scales `qwen-api` `0 -> 1` and AKS boots a T4 node.
- **Scale out (`1 -> 2`):** concurrent streaming load beyond `targetConcurrency`
  (or Prometheus `vllm:num_requests_waiting` / `vllm:gpu_cache_usage_perc` in
  warm-baseline mode) scales `qwen-api` up to 2 GPU replicas.
- **Scale down (`-> 0`):** after `600s` idle cooldown, KEDA drops pods to `0` and
  AKS reclaims the GPU VMs.

## Further reading

- [Prerequisites](prerequisites.md) · [Cost](cost.md)
- Runbooks: [GPU stack bootstrap](runbooks/gpu-stack-bootstrap.md),
  [Qwen deployment](runbooks/qwen-deployment.md),
  [ArgoCD bootstrap](runbooks/argocd-bootstrap.md),
  [Entra ID OIDC setup](runbooks/entra-oidc-setup.md),
  [vLLM troubleshooting](runbooks/vllm-troubleshooting.md)
