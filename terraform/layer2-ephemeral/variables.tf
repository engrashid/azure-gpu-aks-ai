# ── Azure identity ─────────────────────────────────────────────────────────────

variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "tenant_id" {
  description = "Azure Entra ID tenant ID"
  type        = string
}

# ── Placement & naming ─────────────────────────────────────────────────────────

variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "eastus"
}

variable "environment" {
  description = "Environment name; appears in resource names and tags"
  type        = string
  default     = "dev"
}

variable "prefix" {
  description = "Short name prefix used across every resource name"
  type        = string
  default     = "qwen"
}

variable "unique_suffix" {
  description = "Optional lowercase alphanumeric suffix (0–8 chars) matching Layer 1 bootstrap unique_suffix for the tfstate storage account"
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^[a-z0-9]{0,8}$", var.unique_suffix))
    error_message = "unique_suffix must be 0–8 lowercase alphanumeric characters."
  }
}

variable "cost_center" {
  description = "Cost-center value for the cost_center tag"
  type        = string
  default     = "experimental"
}

# ── Layer 1 remote state overrides (optional) ──────────────────────────────────

variable "state_resource_group_name" {
  description = "Override Layer 1 state resource group name (defaults to rg-<prefix>-persistent-<environment>)"
  type        = string
  default     = ""
}

variable "state_storage_account_name" {
  description = "Override Layer 1 state storage account name (defaults to st<prefix>tfstate<environment><unique_suffix>)"
  type        = string
  default     = ""
}

# ── AKS ────────────────────────────────────────────────────────────────────────

variable "kubernetes_version" {
  description = "Kubernetes control-plane version (e.g. '1.35')"
  type        = string
  default     = "1.35"
}

variable "gpu_zone" {
  description = "Availability zone for the GPU node pool. Verify Standard_NC4as_T4_v3 quota in that zone."
  type        = string
  default     = "1"
}

variable "bastion_enabled" {
  description = "Deploy Azure Bastion Standard host in the hub VNet"
  type        = bool
  default     = false
}

# ── API server IP allowlist ────────────────────────────────────────────────────

variable "api_server_authorized_ip_ranges" {
  description = <<-EOT
    CIDR ranges allowed to reach the public AKS API server.
    MUST include every operator's current public IP as a /32.
    Find yours: curl -s https://api.ipify.org
  EOT
  type        = list(string)

  validation {
    condition     = length(var.api_server_authorized_ip_ranges) > 0
    error_message = "At least one authorized IP range is required. Add your laptop public IP as X.X.X.X/32."
  }
}

# ── GitOps / ArgoCD ────────────────────────────────────────────────────────────

variable "argocd_enabled" {
  description = "Provision Kubernetes namespaces, Workload Identity SA, secrets, ArgoCD, and the root app-of-apps in a single apply."
  type        = bool
  default     = true
}

variable "argocd_chart_version" {
  description = "argo/argo-cd Helm chart version."
  type        = string
  default     = "9.5.2"
}

variable "gitops_repo_url" {
  description = "HTTPS URL of the GitOps repository ArgoCD will clone."
  type        = string
  default     = "https://github.com/engrashid/azure-gpu-aks-ai.git"
}

variable "gitops_target_revision" {
  description = "Git branch, tag, or commit SHA ArgoCD reconciles."
  type        = string
  default     = "main"
}

variable "azdo_pat" {
  description = "GitHub / Azure DevOps PAT with Read scope for private GitOps repos. Leave empty for public repos."
  type        = string
  sensitive   = true
  default     = ""
}

# ── Gateway API endpoints & Entra ID OIDC app ──────────────────────────────────

variable "public_domain" {
  description = "Public DNS zone for the chat UI (chat.<domain>)."
  type        = string
  default     = "example.com"
}

variable "acme_email" {
  description = "Contact e-mail for Let's Encrypt ACME certificate notifications."
  type        = string
  default     = "admin@example.com"
}

variable "m2m_hostname" {
  description = "Private / Tailscale hostname routed to vLLM on Envoy Gateway's internal LoadBalancer (10.1.1.100)."
  type        = string
  default     = "qwen.dev.internal"
}

variable "entra_oidc_client_id" {
  description = "Client (application) ID of the Entra ID app registration enforced by Envoy Gateway SecurityPolicy."
  type        = string
}

variable "entra_oidc_app_object_id" {
  description = "Object ID of the Entra ID app registration (used by Terraform to generate the OIDC client secret)."
  type        = string
}
