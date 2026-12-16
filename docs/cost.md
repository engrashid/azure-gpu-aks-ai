# Cost

Azure prices vary by region, currency, agreement (PAYG, EA, MCA, CSP),
reservations, and savings plans. This page lists every billable SKU created by
Terraform and a repeatable method to estimate cost for your region.

> Always confirm with the [Azure Pricing Calculator](https://azure.microsoft.com/pricing/calculator/)
> for **your** region and agreement.

## Billable resources

### Layer 1 – persistent (runs 24/7)

| Resource | SKU / setting in code | Billing unit | Pricing page |
|---|---|---|---|
| Container Registry | Premium (Private Link + dedicated data endpoints) | per registry per day + storage | [ACR pricing](https://azure.microsoft.com/pricing/details/container-registry/) |
| Key Vault | standard (RBAC) | per 10k operations | [Key Vault pricing](https://azure.microsoft.com/pricing/details/key-vault/) |
| Storage – Terraform state | StorageV2, Standard LRS, Hot (keyless) | GB-month + transactions | [Blob Storage pricing](https://azure.microsoft.com/pricing/details/storage/blobs/) |
| Storage – model weights | StorageV2, Standard LRS, Hot (~5 GiB AWQ weights) | GB-month + transactions | [Blob Storage pricing](https://azure.microsoft.com/pricing/details/storage/blobs/) |
| Managed identity, Entra groups | — | no charge | — |

### Layer 2 – ephemeral (only while deployed)

| Resource | SKU / setting in code | Billing unit | Pricing page |
|---|---|---|---|
| AKS control plane | `sku_tier = "Standard"` | per cluster-hour | [AKS pricing](https://azure.microsoft.com/pricing/details/kubernetes-service/) |
| System node pool | 2 × Standard_D2s_v3, 128 GB managed OS disk | per VM-hour + disk | [Linux VM pricing](https://azure.microsoft.com/pricing/details/virtual-machines/linux/) |
| User node pool | 1–3 × Standard_D2s_v3, 128 GB OS disk | per VM-hour + disk | [Linux VM pricing](https://azure.microsoft.com/pricing/details/virtual-machines/linux/) |
| GPU node pool | **0–2** × Standard_NC4as_T4_v3 (0 when idle!) | per active VM-hour + disk | [Linux VM pricing](https://azure.microsoft.com/pricing/details/virtual-machines/linux/) |
| Azure Firewall | Basic (`AZFW_VNet`) + 2 Standard public IPs | deployment-hour + GB processed | [Azure Firewall pricing](https://azure.microsoft.com/pricing/details/azure-firewall/) |
| Envoy Gateway LoadBalancer IP | 1 Standard static Public IP (`pip-gw-*`, replaces ~\$180/mo App Gateway) | per IP-hour + LB rules | [Load Balancer pricing](https://azure.microsoft.com/pricing/details/load-balancer/) |
| Private endpoints | 3 endpoints (ACR, Key Vault, model storage) | per endpoint-hour + GB | [Private Link pricing](https://azure.microsoft.com/pricing/details/private-link/) |
| Private DNS zones | 3 zones (`privatelink.azurecr.io`, `vaultcore`, `blob`) | per zone-month + queries | [Azure DNS pricing](https://azure.microsoft.com/pricing/details/dns/) |
| VNet peering | hub <-> spoke | per GB transferred | [Virtual Network pricing](https://azure.microsoft.com/pricing/details/virtual-network/) |
| Log Analytics | PerGB2018, 30-day retention, 5 GB/day cap | per GB ingested | [Azure Monitor pricing](https://azure.microsoft.com/pricing/details/monitor/) |
| Managed Grafana | Standard | per instance-hour + active user | [Managed Grafana pricing](https://azure.microsoft.com/pricing/details/managed-grafana/) |
| Azure Bastion | Standard (`bastion_enabled = false` by default) | per hour when enabled | [Bastion pricing](https://azure.microsoft.com/pricing/details/azure-bastion/) |

## Cost levers

- **Automatic \$0 idle GPU spend:** `qwen-api` defaults to KEDA HTTP Add-on
  `minReplicaCount: 0`, so after 10 minutes of inactivity pods drop to `0` and
  AKS scales the T4 GPU node pool to `0` nodes automatically.
- **Replaced Application Gateway with Envoy Gateway:** saves the fixed
  `Application Gateway Standard_v2` hourly + capacity-unit charge while Layer 2
  is running.
- **`terraform destroy` Layer 2 overnight/weekends:** eliminates AKS, Firewall,
  D-series nodes, Private Endpoints, and Grafana charges while preserving all
  mirrored images, weights, identities, and Key Vault in Layer 1.
