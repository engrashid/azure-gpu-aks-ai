# ── Resource group ─────────────────────────────────────────────────────────────

output "resource_group_name" {
  description = "Name of the ephemeral resource group"
  value       = azurerm_resource_group.main.name
}

# ── AKS ────────────────────────────────────────────────────────────────────────

output "aks_cluster_name" {
  description = "Name of the AKS cluster"
  value       = module.aks.cluster_name
}

output "aks_cluster_fqdn" {
  description = "FQDN of the AKS API server"
  value       = module.aks.cluster_fqdn
}

output "aks_node_resource_group" {
  description = "Auto-generated node resource group (contains VMs, disks, NICs)"
  value       = module.aks.node_resource_group
}

# ── Networking & Envoy Gateway ─────────────────────────────────────────────────

output "firewall_private_ip" {
  description = "Private IP of the Azure Firewall (UDR next-hop for aks-subnet)"
  value       = module.networking.firewall_private_ip
}

output "bastion_name" {
  description = "Name of the Azure Bastion host (empty when bastion_enabled=false)"
  value       = module.networking.bastion_name
}

output "gateway_public_ip" {
  description = "Static Public IP of Envoy Gateway — point your DNS A record for chat.<public_domain> here"
  value       = module.networking.gateway_public_ip
}

output "chat_ui_url" {
  description = "Public URL of the Entra ID–protected Open WebUI chat interface"
  value       = "https://chat.${var.public_domain}"
}

output "internal_gateway_ip" {
  description = "Static internal VNet IP of Envoy Gateway for private M2M OpenAI-compatible API calls"
  value       = "10.1.1.100"
}

# ── Monitoring ─────────────────────────────────────────────────────────────────

output "grafana_endpoint" {
  description = "HTTPS endpoint for the Managed Grafana UI"
  value       = module.monitoring.grafana_endpoint
}

output "law_workspace_id" {
  description = "Azure resource ID of the Log Analytics workspace"
  value       = module.monitoring.law_workspace_id
}

# ── Convenience & ArgoCD ───────────────────────────────────────────────────────

output "get_credentials_command" {
  description = "Run this command to configure kubectl after apply"
  value       = "az aks get-credentials --resource-group ${azurerm_resource_group.main.name} --name ${module.aks.cluster_name} --overwrite-existing && kubelogin convert-kubeconfig -l azurecli"
}

output "argocd_admin_password" {
  description = "ArgoCD initial admin password (port-forward only; never publicly exposed)"
  sensitive   = true
  value       = module.argocd.admin_password
}

output "argocd_port_forward_command" {
  description = "Command to open the ArgoCD UI locally on http://localhost:8080"
  value       = module.argocd.port_forward_command
}

# ── Machine-to-machine access ─────────────────────────────────────────────────

output "qwen_api_key" {
  description = "vLLM Bearer API key (automatically wired into Open WebUI and required for M2M /v1/* callers)"
  sensitive   = true
  value       = module.workload_secrets.qwen_api_key
}
