variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "tenant_id" {
  description = "Azure tenant ID (required for Key Vault)"
  type        = string
}

variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "eastus"
}

variable "environment" {
  description = "Environment name; drives resource names and tags"
  type        = string
  default     = "dev"
}

variable "prefix" {
  description = "Short name prefix used across all resource names"
  type        = string
  default     = "qwen"
}

variable "cost_center" {
  description = "Cost-center value for the cost_center tag"
  type        = string
  default     = "experimental"
}

variable "additional_admin_member_object_ids" {
  description = "Object IDs of extra AAD users/SPs to add to aks-admins and grafana-admins groups"
  type        = list(string)
  default     = []
}

variable "additional_reader_member_object_ids" {
  description = "Object IDs of extra AAD users/SPs to add to aks-vllm-readers group"
  type        = list(string)
  default     = []
}

variable "unique_suffix" {
  description = "Optional lowercase alphanumeric suffix (0–8 chars) matching bootstrap unique_suffix for the tfstate storage account"
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^[a-z0-9]{0,8}$", var.unique_suffix))
    error_message = "unique_suffix must be 0–8 lowercase alphanumeric characters."
  }
}

variable "acr_public_network_access_enabled" {
  description = "Allow public access to ACR during initial `az acr import` / CI runs. Set false after Layer 2 Private Endpoint is active if running from a private runner/VPN."
  type        = bool
  default     = true
}

variable "model_storage_public_network_access_enabled" {
  description = "Allow public access to model storage during initial `upload-model.sh` runs. Set false after weights are uploaded and Layer 2 Private Endpoint is active."
  type        = bool
  default     = true
}

variable "keyvault_public_network_access_enabled" {
  description = "Allow public access to Key Vault during initial secret seeding. Set false after Layer 2 Private Endpoint is active."
  type        = bool
  default     = true
}
