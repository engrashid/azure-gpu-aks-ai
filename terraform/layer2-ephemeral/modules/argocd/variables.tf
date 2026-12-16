variable "enabled" {
  description = "Install and manage ArgoCD and the root app-of-apps."
  type        = bool
  default     = true
}

variable "argocd_chart_version" {
  description = "argo/argo-cd Helm chart version to install."
  type        = string
  default     = "9.5.2"
}

variable "gitops_repo_url" {
  description = "HTTPS URL of the GitOps repository ArgoCD will clone."
  type        = string
}

variable "gitops_target_revision" {
  description = "Git branch, tag, or commit SHA ArgoCD reconciles."
  type        = string
  default     = "main"
}

variable "azdo_pat" {
  description = "Personal Access Token for private Git repositories. Leave empty for public forks."
  type        = string
  sensitive   = true
  default     = ""
}

variable "aks_admins_group_object_id" {
  description = "Object ID of the AKS Admins Entra group injected into AppProject RBAC."
  type        = string
  default     = ""
}

variable "redis_password" {
  description = "Password for ArgoCD Redis. Leave empty to auto-generate."
  type        = string
  sensitive   = true
  default     = ""
}

variable "acr_login_server" {
  description = "Layer 1 ACR login server FQDN (e.g. acrqwendevxxxx.azurecr.io) injected into all platform & workload apps."
  type        = string
}

variable "public_domain" {
  description = "Public DNS zone for chat.<domain>."
  type        = string
}

variable "gateway_public_ip_name" {
  description = "Name of the static Azure Public IP resource bound by Envoy Gateway."
  type        = string
}

variable "ephemeral_resource_group_name" {
  description = "Name of the Layer 2 ephemeral resource group owning the Gateway Public IP."
  type        = string
}

variable "persistent_resource_group_name" {
  description = "Name of the Layer 1 persistent resource group owning the model storage account."
  type        = string
}

variable "model_storage_account_name" {
  description = "Name of the Layer 1 model weights storage account."
  type        = string
}

variable "vllm_identity_client_id" {
  description = "Client ID of the Layer 1 vLLM managed identity."
  type        = string
}

variable "tenant_id" {
  description = "Azure Entra ID tenant ID."
  type        = string
}

variable "entra_oidc_client_id" {
  description = "Application (client) ID of the Entra ID app registration for Envoy Gateway OIDC."
  type        = string
}

variable "acme_email" {
  description = "Contact e-mail for Let's Encrypt ACME certificate expiry notices."
  type        = string
}

variable "m2m_hostname" {
  description = "Internal / Tailscale hostname routed by Envoy Gateway's private M2M listener."
  type        = string
}
