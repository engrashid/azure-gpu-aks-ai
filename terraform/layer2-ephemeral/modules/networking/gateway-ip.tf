# =============================================================================
# Envoy Gateway Static Public IP
#
# Pre-allocated Standard Static Public IP in the ephemeral resource group.
# Envoy Gateway's public-gateway EnvoyProxy binds to this IP via Azure cloud
# controller LoadBalancer annotations (`azure-pip-name` + `azure-load-balancer-resource-group`),
# giving `chat.<public_domain>` a deterministic IP immediately after `terraform apply`
# while eliminating the ~$180/mo Application Gateway Standard_v2 + AGIC stack.
# =============================================================================

resource "azurerm_public_ip" "gateway" {
  name                = "pip-gw-${var.name_prefix}-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2"]
  tags                = var.tags
}
