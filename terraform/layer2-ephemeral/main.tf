# =============================================================================
# Layer 2 — Ephemeral Infrastructure Root (Single-Apply Spin & Ready)
#
# Wires networking (Azure Firewall + Private Endpoints for ACR/KV/Blob + static
# Gateway IP), monitoring, AKS (Blob CSI + Workload Identity + 0–2 T4 GPU pool),
# workload namespaces/secrets, and ArgoCD app-of-apps with live cluster config
# injection. Fully destroyable when idle; Layer 1 assets remain untouched.
# =============================================================================

locals {
  state_rg_name = var.state_resource_group_name != "" ? var.state_resource_group_name : "rg-${var.prefix}-persistent-${var.environment}"
  state_sa_name = var.state_storage_account_name != "" ? var.state_storage_account_name : "st${var.prefix}tfstate${var.environment}${var.unique_suffix}"
}

# ── Layer 1 remote state ───────────────────────────────────────────────────────

data "terraform_remote_state" "layer1" {
  backend = "azurerm"
  config = {
    resource_group_name  = local.state_rg_name
    storage_account_name = local.state_sa_name
    container_name       = "tfstate-layer1"
    key                  = "layer1.tfstate"
    use_azuread_auth     = true
  }
}

# ── Ephemeral resource group ───────────────────────────────────────────────────

resource "azurerm_resource_group" "main" {
  name     = "rg-${var.prefix}-ephemeral-${var.environment}"
  location = var.location
  tags     = local.tags
}

# ── Networking ─────────────────────────────────────────────────────────────────
# Hub-spoke VNets, Azure Firewall (Basic, zero-wildcard-CDN lockdown), NSGs,
# UDR route table, Private Endpoints + Private DNS for ACR, Key Vault & Blob,
# and static Standard Public IP for Envoy Gateway.

module "networking" {
  source = "./modules/networking"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  tags                = local.tags
  name_prefix         = var.prefix
  environment         = var.environment

  acr_id                   = data.terraform_remote_state.layer1.outputs.acr_id
  keyvault_id              = data.terraform_remote_state.layer1.outputs.keyvault_id
  model_storage_account_id = data.terraform_remote_state.layer1.outputs.model_storage_account_id

  public_domain   = var.public_domain
  bastion_enabled = var.bastion_enabled
}

# ── Monitoring ─────────────────────────────────────────────────────────────────

module "monitoring" {
  source = "./modules/monitoring"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  tags                = local.tags
  name_prefix         = var.prefix
  environment         = var.environment

  grafana_admin_group_object_id = data.terraform_remote_state.layer1.outputs.grafana_admins_group_object_id
}

# ── AKS ────────────────────────────────────────────────────────────────────────

module "aks" {
  source = "./modules/aks"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  tags                = local.tags
  name_prefix         = var.prefix
  environment         = var.environment

  aks_subnet_id    = module.networking.aks_subnet_id
  law_workspace_id = module.monitoring.law_workspace_id

  acr_id           = data.terraform_remote_state.layer1.outputs.acr_id
  vllm_identity_id = data.terraform_remote_state.layer1.outputs.vllm_identity_id

  tenant_id              = var.tenant_id
  admin_group_object_ids = [data.terraform_remote_state.layer1.outputs.aks_admins_group_object_id]

  kubernetes_version = var.kubernetes_version
  gpu_zone           = var.gpu_zone

  api_server_authorized_ip_ranges = concat(
    var.api_server_authorized_ip_ranges,
    ["${module.networking.firewall_public_ip}/32"]
  )

  depends_on = [module.networking, module.monitoring]
}

# ── Workload Namespaces, Identity SA & Secrets ─────────────────────────────────
# Runs before ArgoCD root app sync so every namespace, Workload Identity SA,
# Entra OIDC secret, and synced vLLM API key already exist when apps reconcile.

module "workload_secrets" {
  source = "./modules/workload-secrets"

  enabled = var.argocd_enabled

  vllm_identity_client_id  = data.terraform_remote_state.layer1.outputs.vllm_identity_client_id
  entra_oidc_app_object_id = var.entra_oidc_app_object_id

  depends_on = [module.aks]
}

# ── ArgoCD + Zero-Touch App-of-Apps Config Injection ──────────────────────────

module "argocd" {
  source = "./modules/argocd"

  enabled                = var.argocd_enabled
  argocd_chart_version   = var.argocd_chart_version
  gitops_repo_url        = var.gitops_repo_url
  gitops_target_revision = var.gitops_target_revision
  azdo_pat               = var.azdo_pat

  aks_admins_group_object_id     = data.terraform_remote_state.layer1.outputs.aks_admins_group_object_id
  acr_login_server               = data.terraform_remote_state.layer1.outputs.acr_login_server
  persistent_resource_group_name = data.terraform_remote_state.layer1.outputs.resource_group_name
  model_storage_account_name     = data.terraform_remote_state.layer1.outputs.model_storage_account_name
  vllm_identity_client_id        = data.terraform_remote_state.layer1.outputs.vllm_identity_client_id

  ephemeral_resource_group_name = azurerm_resource_group.main.name
  gateway_public_ip_name        = module.networking.gateway_public_ip_name
  public_domain                 = var.public_domain
  acme_email                    = var.acme_email
  m2m_hostname                  = var.m2m_hostname
  tenant_id                     = var.tenant_id
  entra_oidc_client_id          = var.entra_oidc_client_id

  depends_on = [module.aks, module.workload_secrets]
}
