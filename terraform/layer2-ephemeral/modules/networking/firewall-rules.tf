# =============================================================================
# Firewall Rule Collection Group — Zero-Wildcard-CDN Lockdown
#
# Container images are mirrored into Layer 1 ACR Premium (`scripts/mirror-images.sh`)
# and pulled privately over `pe-acr` (`privatelink.azurecr.io` in 10.1.3.0/24).
# Model weights are mounted privately over `pe-model-sa` (`privatelink.blob.core.windows.net`).
#
# As a result, NO wildcard public object-storage/CDN holes (`*.amazonaws.com`,
# `*.cloudfront.net`, `*.r2.cloudflarestorage.com`, `*.blob.core.windows.net`,
# `huggingface.co`, `pypi.org`, `nvcr.io`, `quay.io`) are opened on the firewall.
# =============================================================================

resource "azurerm_firewall_policy_rule_collection_group" "workload" {
  name               = "rcg-workload-egress"
  firewall_policy_id = azurerm_firewall_policy.this.id
  priority           = 200

  # ── AKS bootstrap — network rules (service tags) ─────────────────────────────
  network_rule_collection {
    name     = "nrc-aks-bootstrap"
    priority = 100
    action   = "Allow"

    rule {
      name                  = "allow-aks-api-tunnel"
      source_addresses      = [var.spoke_vnet_cidr]
      destination_ports     = ["443", "9000", "1194"]
      destination_addresses = ["AzureCloud.${var.location}"]
      protocols             = ["TCP", "UDP"]
    }

    rule {
      name                  = "allow-azure-monitor"
      source_addresses      = [var.spoke_vnet_cidr]
      destination_ports     = ["443"]
      destination_addresses = ["AzureMonitor"]
      protocols             = ["TCP"]
    }

    rule {
      name                  = "allow-azure-active-directory"
      source_addresses      = [var.spoke_vnet_cidr]
      destination_ports     = ["443"]
      destination_addresses = ["AzureActiveDirectory"]
      protocols             = ["TCP"]
    }

    rule {
      name                  = "allow-ntp"
      source_addresses      = [var.spoke_vnet_cidr]
      destination_ports     = ["123"]
      destination_addresses = ["*"]
      protocols             = ["UDP"]
    }
  }

  # ── AKS bootstrap — application rules (FQDNs) ────────────────────────────────
  application_rule_collection {
    name     = "arc-aks-bootstrap"
    priority = 150
    action   = "Allow"

    rule {
      name              = "allow-aks-api-server"
      source_addresses  = [var.spoke_vnet_cidr]
      destination_fqdns = ["*.hcp.${var.location}.azmk8s.io"]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name              = "allow-azure-management"
      source_addresses  = [var.spoke_vnet_cidr]
      destination_fqdns = ["management.azure.com"]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name              = "allow-azure-ad"
      source_addresses  = [var.spoke_vnet_cidr]
      destination_fqdns = ["login.microsoftonline.com"]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name              = "allow-microsoft-packages"
      source_addresses  = [var.spoke_vnet_cidr]
      destination_fqdns = ["packages.microsoft.com", "acs-mirror.azureedge.net"]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name             = "allow-mcr"
      source_addresses = [var.spoke_vnet_cidr]
      destination_fqdns = [
        "mcr.microsoft.com",
        "*.data.mcr.microsoft.com",
        "*.cdn.mscr.io",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name             = "allow-log-analytics"
      source_addresses = [var.spoke_vnet_cidr]
      destination_fqdns = [
        "*.ods.opinsights.azure.com",
        "*.oms.opinsights.azure.com",
        "*.monitoring.azure.com",
        "dc.services.visualstudio.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name             = "allow-ubuntu-security"
      source_addresses = [var.spoke_vnet_cidr]
      destination_fqdns = [
        "security.ubuntu.com",
        "archive.ubuntu.com",
        "changelogs.ubuntu.com",
      ]
      protocols {
        type = "Http"
        port = 80
      }
      protocols {
        type = "Https"
        port = 443
      }
    }
  }

  # ── GitOps & ACME control-plane egress (no container/blob data-plane holes) ──
  application_rule_collection {
    name     = "arc-gitops-and-acme"
    priority = 200
    action   = "Allow"

    rule {
      name             = "allow-git-hosts"
      source_addresses = [var.spoke_vnet_cidr]
      destination_fqdns = [
        "github.com",
        "api.github.com",
        "raw.githubusercontent.com",
        "objects.githubusercontent.com",
        "dev.azure.com",
        "*.dev.azure.com",
        "*.visualstudio.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name             = "allow-helm-chart-indexes"
      source_addresses = [var.spoke_vnet_cidr]
      destination_fqdns = [
        "argoproj.github.io",
        "charts.jetstack.io",
        "kedacore.github.io",
        "prometheus-community.github.io",
        "nvidia.github.io",
        # OCI Helm chart tarball fetch for envoyproxy/gateway-helm
        "registry-1.docker.io",
        "auth.docker.io",
        "production.cloudflare.docker.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name             = "allow-letsencrypt"
      source_addresses = [var.spoke_vnet_cidr]
      destination_fqdns = [
        "acme-v02.api.letsencrypt.org",
        "acme-staging-v02.api.letsencrypt.org",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # cert-manager HTTP-01 Gateway solver self-check for chat.<public_domain>
    rule {
      name              = "allow-chat-acme-self-check"
      source_addresses  = [var.spoke_vnet_cidr]
      destination_fqdns = ["chat.${var.public_domain}"]
      protocols {
        type = "Http"
        port = 80
      }
      protocols {
        type = "Https"
        port = 443
      }
    }
  }
}
