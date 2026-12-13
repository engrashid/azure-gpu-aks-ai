# Runbook: ArgoCD Operations & Bootstrap

Layer 2 installs ArgoCD automatically during `terraform apply` (`argocd_enabled = true` by default) and injects all live cluster outputs into `platform-bootstrap` (`gitops/bootstrap/root-app.yaml`).

---

## Accessing the ArgoCD UI (Private Only)

ArgoCD is never exposed on a public LoadBalancer. Open it locally via port-forward:

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:80
```

Retrieve the initial `admin` password:

```bash
terraform -chdir=terraform/layer2-ephemeral output -raw argocd_admin_password
```

Then visit `http://localhost:8080`.

---

## Checking Sync Waves

`platform-bootstrap` (`gitops/charts/app-of-apps`) reconciles components in dependency order:

| Wave | Applications | Purpose |
|---|---|---|
| `-1` | `envoy-gateway` | Gateway API v1.2.1 CRDs + Envoy Gateway controller |
| `0` | `cert-manager` | TLS certificate controller (`--enable-gateway-api`) |
| `1` | `prometheus`, `keda`, `nvidia-device-plugin` | Metrics scraper, autoscaler core, GPU DaemonSet |
| `2` | `keda-http-addon`, `gateway-config` | Scale-to-zero HTTP interceptor, Gateways, ClusterIssuers, HTTPS 301 |
| `3` | `qwen-api`, `open-webui` | vLLM inference (`HTTPScaledObject`) + Entra OIDC Chat UI |

Inspect status:

```bash
kubectl get applications -n argocd
```

---

## Importing an Existing Manual ArgoCD Install

If ArgoCD was previously installed via `scripts/bootstrap-argocd.sh`, import it into Layer 2 Terraform state with:

```bash
cd terraform/layer2-ephemeral
bash ../../scripts/import-argocd-state.sh
```
