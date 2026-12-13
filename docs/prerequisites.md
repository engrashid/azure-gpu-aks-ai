# Prerequisites

What you need to **deploy** the platform. To only **validate** changes locally
(`make validate`), no Azure account is required — see
[CONTRIBUTING.md](../CONTRIBUTING.md#prerequisites).

## Azure

- An Azure subscription where you can create resource groups and role
  assignments (**Owner**, or **Contributor** + **Role Based Access Control
  Administrator**).
- Entra ID permissions to create **security groups** (Layer 1 `modules/groups`)
  and one **App Registration** for Envoy Gateway OIDC SSO — see
  [entra-oidc-setup.md](runbooks/entra-oidc-setup.md).
- **GPU quota** for `Standard NCASv3_T4 Family vCPUs` in your region:
  4 vCPUs per GPU node (**8 vCPUs** for `max_count = 2`).
- Regular vCPU quota for `Standard DSv3 Family` (system 2 + user up to 3
  nodes × 2 vCPUs = 10 vCPUs).
- Registered Azure resource providers:

  ```bash
  for ns in Microsoft.ContainerService Microsoft.ContainerRegistry Microsoft.KeyVault \
            Microsoft.Storage Microsoft.Network Microsoft.ManagedIdentity \
            Microsoft.OperationalInsights Microsoft.Insights Microsoft.Dashboard; do
    az provider register --namespace "$ns"
  done
  ```

## DNS

- A domain you control (`public_domain`, e.g. `example.com`) where you can
  create an `A` record for `chat.<domain>` pointing at Envoy Gateway's static
  Public IP (`terraform -chdir=terraform/layer2-ephemeral output -raw gateway_public_ip`).

## Local tools

| Tool | Minimum version | Used by |
|---|---|---|
| Azure CLI (`az`) | 2.60 | Terraform auth, `upload-model.sh`, `mirror-images.sh` |
| Terraform | 1.9 (CI uses 1.17.1) | both layers |
| kubelogin | current | Entra ID auth for kubectl/helm/Terraform providers |
| kubectl | 1.29 | cluster operations |
| Helm | 3.14 (CI uses 4.3.1) | ArgoCD install, chart checks |
| jq, curl | jq 1.6 | scripts |
| Python 3 + pip | 3.9+ | `scripts/upload-model.sh` (`huggingface_hub`) |
| bash | 4.0 | `scripts/validate-and-test.sh` (macOS: `brew install bash`) |
| azcopy | optional | faster parallel model upload |

## Next steps

Follow [Entra ID OIDC setup](runbooks/entra-oidc-setup.md),
[GPU stack bootstrap](runbooks/gpu-stack-bootstrap.md), and
[Qwen deployment](runbooks/qwen-deployment.md).
