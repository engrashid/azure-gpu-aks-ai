data "azurerm_resource_group" "main" {
  name = var.resource_group_name
}

# Grants the AKS kubelet identity (used by every node for image pulls)
# the AcrPull role on the Layer 1 Container Registry over Private Endpoint.
resource "azurerm_role_assignment" "acr_pull" {
  scope                = var.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
}

# Grants the AKS control-plane managed identity Network Contributor on the
# ephemeral resource group so cloud-controller-manager can bind the pre-allocated
# Envoy Gateway static Public IP (`pip-gw-*`) and provision internal LoadBalancers
# on `spoke-vnet` (`aks-subnet`).
resource "azurerm_role_assignment" "aks_network_contributor" {
  scope                = data.azurerm_resource_group.main.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_kubernetes_cluster.main.identity[0].principal_id
}
