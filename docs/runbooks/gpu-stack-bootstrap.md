# Runbook: GPU Stack Bootstrap (Spin & Ready)

End-to-end bring-up sequence for the private Qwen3-8B GPU inference platform.

---

## Spin-up order

```
1. Entra ID OIDC App Registration    -> docs/runbooks/entra-oidc-setup.md
2. terraform apply (layer1/bootstrap)-> keyless remote-state storage account
3. terraform apply (layer1)          -> ACR Premium, Key Vault, keyless model storage, identities, Entra groups
4. bash scripts/upload-model.sh      -> keyless Entra OAuth upload of Qwen3-8B-AWQ weights
5. bash scripts/mirror-images.sh     -> server-side `az acr import` of all pinned container images
6. terraform apply (layer2)          -> single apply: network, Firewall, PEs, AKS, namespaces/secrets, ArgoCD
7. DNS A record                      -> chat.<public_domain> -> `terraform output -raw gateway_public_ip`
```

No manual `kubectl create secret`, `kubectl create namespace`, or `gitops/` YAML edits are required.

---

## Step 1 — Bootstrap Remote State & Apply Layer 1

```bash
# 1a. Bootstrap remote state (once per subscription)
cd terraform/layer1-persistent/bootstrap
cp terraform.tfvars.example terraform.tfvars
# Edit subscription_id and optional unique_suffix (e.g. "a1b2")
terraform init
terraform apply -var-file=terraform.tfvars

STATE_SA=$(terraform output -raw state_storage_account_name)
STATE_RG=$(terraform output -raw resource_group_name)

# 1b. Apply Layer 1 persistent assets
cd ..
cp terraform.tfvars.example terraform.tfvars
# Edit subscription_id, tenant_id, and matching unique_suffix
terraform init \
  -backend-config="resource_group_name=${STATE_RG}" \
  -backend-config="storage_account_name=${STATE_SA}"

terraform import -var-file=terraform.tfvars azurerm_resource_group.persistent "/subscriptions/<subscription-id>/resourceGroups/${STATE_RG}"
terraform import -var-file=terraform.tfvars azurerm_storage_account.tfstate "/subscriptions/<subscription-id>/resourceGroups/${STATE_RG}/providers/Microsoft.Storage/storageAccounts/${STATE_SA}"
terraform import -var-file=terraform.tfvars azurerm_storage_container.tfstate_layer1 "https://${STATE_SA}.blob.core.windows.net/tfstate-layer1"
terraform import -var-file=terraform.tfvars azurerm_storage_container.tfstate_layer2 "https://${STATE_SA}.blob.core.windows.net/tfstate-layer2"

terraform apply -var-file=terraform.tfvars
cd ../..
```

---

## Step 2 — Upload Model Weights & Mirror Container Images

```bash
export AZURE_SUBSCRIPTION_ID="<subscription-id>"

# Keyless Entra ID upload of Qwen/Qwen3-8B-AWQ -> Blob Storage
bash scripts/upload-model.sh

# Server-side `az acr import` of all 21 pinned platform & workload images -> ACR Premium
bash scripts/mirror-images.sh
```

---

## Step 3 — Single-Apply Layer 2

```bash
cd terraform/layer2-ephemeral
cp terraform.tfvars.example terraform.tfvars
# Fill in subscription_id, tenant_id, unique_suffix, your public IP (/32),
# gitops_repo_url, public_domain, entra_oidc_client_id, and entra_oidc_app_object_id.

terraform init \
  -backend-config="resource_group_name=${STATE_RG}" \
  -backend-config="storage_account_name=${STATE_SA}"

terraform apply -var-file=terraform.tfvars
```

Point your DNS `A` record for `chat.<public_domain>` at:

```bash
terraform output -raw gateway_public_ip
```

---

## Verifying a Healthy Cluster

```bash
eval "$(terraform -chdir=terraform/layer2-ephemeral output -raw get_credentials_command)"

# All ArgoCD Applications Synced + Healthy
kubectl get applications -n argocd

# Envoy Gateways Programmed
kubectl get gateway -n envoy-gateway-system

# KEDA HTTPScaledObject Ready (0 pods when idle = $0 GPU spend!)
kubectl get httpscaledobject -n gpu-inference
```

Open `https://chat.<public_domain>`, sign in with Entra ID, and send your first prompt — KEDA HTTP Add-on holds the stream while waking the T4 GPU node (`0 -> 1`) and loading Qwen3-8B.
