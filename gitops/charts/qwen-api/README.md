# qwen-api Helm chart

Deploys Qwen3-8B-AWQ via vLLM on AKS GPU nodes (`Standard_NC4as_T4_v3`).

| Component | Detail |
|---|---|
| Image | `<acr>/vllm/vllm-openai:v0.8.5` (pulled over ACR Private Endpoint) |
| Model | `Qwen/Qwen3-8B-AWQ` (AWQ 4-bit, ~5 GiB) |
| GPU | 1× NVIDIA T4 (16 GiB VRAM) |
| API & Auth | OpenAI-compatible on port 8000 (`Authorization: Bearer <qwen-api-key>`) |
| Gateway API | `HTTPRoute` + `BackendTrafficPolicy` (660s streaming timeout) on `internal-gateway` |
| Autoscaling | KEDA HTTP Add-on `HTTPScaledObject` (`0–2` scale-to-zero) + Prometheus `ServiceMonitor` |
| Storage | Keyless Azure Blob CSI (`fuse2`) with Workload Identity OAuth |

## Quick render

```bash
helm template qwen-api gitops/charts/qwen-api \
  -f gitops/envs/dev/qwen-values.yaml
```
