# =============================================================================
# Workload Namespaces, Identity & Secrets
#
# Pre-creates all workload/platform namespaces, the Workload Identity
# ServiceAccount (`vllm-sa`), and sensitive Kubernetes secrets before ArgoCD
# reconciles Applications — eliminating race conditions and manual `kubectl`
# steps on a fresh cluster.
#
# Note: NO storage account keys are stored here or anywhere in the cluster.
# Model weights are mounted purely via Azure Workload Identity OAuth tokens.
# =============================================================================

locals {
  namespaces = toset([
    "envoy-gateway-system",
    "cert-manager",
    "keda",
    "monitoring",
    "gpu-inference",
    "ai-chat",
  ])
}

# ── Namespaces ─────────────────────────────────────────────────────────────────

resource "kubernetes_namespace_v1" "this" {
  for_each = var.enabled ? local.namespaces : toset([])

  metadata {
    name = each.value
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}

# ── vLLM Workload Identity ServiceAccount ─────────────────────────────────────
# Subject contract matches modules/aks/workload-identity.tf:
#   system:serviceaccount:gpu-inference:vllm-sa

resource "kubernetes_service_account_v1" "vllm" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "vllm-sa"
    namespace = kubernetes_namespace_v1.this["gpu-inference"].metadata[0].name
    annotations = {
      "azure.workload.identity/client-id" = var.vllm_identity_client_id
    }
    labels = {
      "azure.workload.identity/use"  = "true"
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}

# ── Entra ID OIDC client secret (Envoy Gateway SecurityPolicy) ────────────────
# Omitting end_date lets Entra ID apply its standard 2-year secret lifetime,
# complying with strict tenant credential policies. Rotate by tainting.

resource "azuread_application_password" "entra_oidc" {
  count          = var.enabled ? 1 : 0
  application_id = "/applications/${var.entra_oidc_app_object_id}"
  display_name   = "envoy-gateway-oidc-terraform"
}

resource "kubernetes_secret_v1" "entra_oidc" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "entra-oidc-secret"
    namespace = kubernetes_namespace_v1.this["ai-chat"].metadata[0].name
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }

  data = {
    "client-secret" = azuread_application_password.entra_oidc[0].value
  }

  lifecycle {
    ignore_changes = [data]
  }
}

# ── vLLM API key (synced to both gpu-inference and ai-chat) ───────────────────
# Enforces Bearer auth on vLLM `/v1/*` routes for M2M consumers and injects the
# exact same key into Open WebUI (`OPENAI_API_KEY`) so in-cluster chat works
# out-of-the-box without 401 errors.

resource "random_password" "qwen_api_key" {
  length  = 48
  special = false
}

resource "kubernetes_secret_v1" "qwen_api_key_vllm" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "qwen-api-key"
    namespace = kubernetes_namespace_v1.this["gpu-inference"].metadata[0].name
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }

  data = {
    "api-key" = random_password.qwen_api_key.result
  }
}

resource "kubernetes_secret_v1" "qwen_api_key_webui" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "qwen-api-key"
    namespace = kubernetes_namespace_v1.this["ai-chat"].metadata[0].name
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }

  data = {
    "api-key" = random_password.qwen_api_key.result
  }
}
