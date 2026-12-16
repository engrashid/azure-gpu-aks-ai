variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus"
}

variable "environment" {
  description = "Environment name (used in resource names and tags)"
  type        = string
  default     = "dev"
}

variable "prefix" {
  description = "Short name prefix used in all resource names"
  type        = string
  default     = "qwen"
}

variable "cost_center" {
  description = "Cost-center value for the cost_center tag"
  type        = string
  default     = "experimental"
}

variable "unique_suffix" {
  description = "Optional lowercase alphanumeric suffix (0–8 chars) appended to the tfstate storage account name to avoid global Azure DNS collisions"
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^[a-z0-9]{0,8}$", var.unique_suffix))
    error_message = "unique_suffix must be 0–8 lowercase alphanumeric characters."
  }
}
