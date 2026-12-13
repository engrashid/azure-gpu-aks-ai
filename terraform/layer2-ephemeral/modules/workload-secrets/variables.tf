variable "enabled" {
  description = "Provision Kubernetes namespaces, Workload Identity ServiceAccount, and secrets."
  type        = bool
  default     = true
}

variable "vllm_identity_client_id" {
  description = "Client ID of the Layer 1 vLLM user-assigned managed identity"
  type        = string
}

variable "entra_oidc_app_object_id" {
  description = "Object ID (not client ID) of the Entra ID app registration used by Envoy Gateway OIDC"
  type        = string
}
