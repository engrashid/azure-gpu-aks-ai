# =============================================================================
# ArgoCD Module — Zero-Touch App-of-Apps Bootstrap
#
# Installs ArgoCD (pulling images from Layer 1 private ACR) and injects live
# Layer 1 + Layer 2 parameters directly into the root Application (`app-of-apps`
# Helm chart) so zero manual edits to `gitops/` YAML files are required.
# =============================================================================

locals {
  placeholder_replacements = {
    "GITOPS_REPO_URL_PLACEHOLDER"       = var.gitops_repo_url
    "GITOPS_TARGET_REV_PLACEHOLDER"     = var.gitops_target_revision
    "ACR_LOGIN_SERVER_PLACEHOLDER"      = var.acr_login_server
    "PUBLIC_DOMAIN_PLACEHOLDER"         = var.public_domain
    "GATEWAY_PIP_NAME_PLACEHOLDER"      = var.gateway_public_ip_name
    "EPHEMERAL_RG_NAME_PLACEHOLDER"     = var.ephemeral_resource_group_name
    "PERSISTENT_RG_NAME_PLACEHOLDER"    = var.persistent_resource_group_name
    "MODEL_STORAGE_ACCOUNT_PLACEHOLDER" = var.model_storage_account_name
    "VLLM_CLIENT_ID_PLACEHOLDER"        = var.vllm_identity_client_id
    "TENANT_ID_PLACEHOLDER"             = var.tenant_id
    "ENTRA_OIDC_CLIENT_ID_PLACEHOLDER"  = var.entra_oidc_client_id
    "ACME_EMAIL_PLACEHOLDER"            = var.acme_email
    "M2M_HOSTNAME_PLACEHOLDER"          = var.m2m_hostname
  }

  # Fold every placeholder replacement over root-app.yaml deterministically.
  root_app_step_0  = file("${path.root}/../../gitops/bootstrap/root-app.yaml")
  root_app_step_1  = replace(local.root_app_step_0, "GITOPS_REPO_URL_PLACEHOLDER", local.placeholder_replacements["GITOPS_REPO_URL_PLACEHOLDER"])
  root_app_step_2  = replace(local.root_app_step_1, "GITOPS_TARGET_REV_PLACEHOLDER", local.placeholder_replacements["GITOPS_TARGET_REV_PLACEHOLDER"])
  root_app_step_3  = replace(local.root_app_step_2, "ACR_LOGIN_SERVER_PLACEHOLDER", local.placeholder_replacements["ACR_LOGIN_SERVER_PLACEHOLDER"])
  root_app_step_4  = replace(local.root_app_step_3, "PUBLIC_DOMAIN_PLACEHOLDER", local.placeholder_replacements["PUBLIC_DOMAIN_PLACEHOLDER"])
  root_app_step_5  = replace(local.root_app_step_4, "GATEWAY_PIP_NAME_PLACEHOLDER", local.placeholder_replacements["GATEWAY_PIP_NAME_PLACEHOLDER"])
  root_app_step_6  = replace(local.root_app_step_5, "EPHEMERAL_RG_NAME_PLACEHOLDER", local.placeholder_replacements["EPHEMERAL_RG_NAME_PLACEHOLDER"])
  root_app_step_7  = replace(local.root_app_step_6, "PERSISTENT_RG_NAME_PLACEHOLDER", local.placeholder_replacements["PERSISTENT_RG_NAME_PLACEHOLDER"])
  root_app_step_8  = replace(local.root_app_step_7, "MODEL_STORAGE_ACCOUNT_PLACEHOLDER", local.placeholder_replacements["MODEL_STORAGE_ACCOUNT_PLACEHOLDER"])
  root_app_step_9  = replace(local.root_app_step_8, "VLLM_CLIENT_ID_PLACEHOLDER", local.placeholder_replacements["VLLM_CLIENT_ID_PLACEHOLDER"])
  root_app_step_10 = replace(local.root_app_step_9, "TENANT_ID_PLACEHOLDER", local.placeholder_replacements["TENANT_ID_PLACEHOLDER"])
  root_app_step_11 = replace(local.root_app_step_10, "ENTRA_OIDC_CLIENT_ID_PLACEHOLDER", local.placeholder_replacements["ENTRA_OIDC_CLIENT_ID_PLACEHOLDER"])
  root_app_step_12 = replace(local.root_app_step_11, "ACME_EMAIL_PLACEHOLDER", local.placeholder_replacements["ACME_EMAIL_PLACEHOLDER"])
  root_app_yaml    = replace(local.root_app_step_12, "M2M_HOSTNAME_PLACEHOLDER", local.placeholder_replacements["M2M_HOSTNAME_PLACEHOLDER"])

  aad_group = var.aks_admins_group_object_id != "" ? var.aks_admins_group_object_id : "<AAD_AKS_ADMINS_GROUP_OBJECT_ID>"
}

# ── argocd namespace ───────────────────────────────────────────────────────────

resource "kubernetes_namespace_v1" "argocd" {
  count = var.enabled ? 1 : 0

  metadata {
    name = "argocd"
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}

# ── Redis password & secret ────────────────────────────────────────────────────

resource "random_password" "redis" {
  count   = var.enabled && var.redis_password == "" ? 1 : 0
  length  = 32
  special = false
}

locals {
  redis_password = var.redis_password != "" ? var.redis_password : (
    length(random_password.redis) > 0 ? random_password.redis[0].result : ""
  )
}

resource "kubernetes_secret_v1" "redis" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "argocd-redis"
    namespace = kubernetes_namespace_v1.argocd[0].metadata[0].name
  }

  data = {
    auth = local.redis_password
  }

  lifecycle {
    ignore_changes = [data]
  }
}

# ── Helm install (private ACR images) ──────────────────────────────────────────

resource "helm_release" "argocd" {
  count = var.enabled ? 1 : 0

  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd_chart_version
  namespace  = kubernetes_namespace_v1.argocd[0].metadata[0].name

  values = [file("${path.root}/../../gitops/bootstrap/argocd-install-values.yaml")]

  set {
    name  = "global.image.repository"
    value = "${var.acr_login_server}/argoproj/argocd"
  }

  set {
    name  = "redis.image.repository"
    value = "${var.acr_login_server}/library/redis"
  }

  wait             = true
  timeout          = 900
  create_namespace = false

  depends_on = [kubernetes_secret_v1.redis]
}

# ── Repository credential (optional for public Git forks, required for private) ─

resource "kubernetes_secret_v1" "repo_cred" {
  count = var.enabled && var.azdo_pat != "" ? 1 : 0

  metadata {
    name      = "argocd-repo-gitops"
    namespace = kubernetes_namespace_v1.argocd[0].metadata[0].name
    labels = {
      "argocd.argoproj.io/secret-type" = "repository"
      "managed-by"                     = "terraform"
    }
  }

  data = {
    type     = "git"
    url      = var.gitops_repo_url
    username = "argocd"
    password = var.azdo_pat
  }

  depends_on = [helm_release.argocd]
}

# ── AppProjects ────────────────────────────────────────────────────────────────

resource "kubectl_manifest" "platform_project" {
  count = var.enabled ? 1 : 0

  yaml_body = replace(
    file("${path.root}/../../gitops/projects/platform-project.yaml"),
    "<AAD_AKS_ADMINS_GROUP_OBJECT_ID>",
    local.aad_group
  )

  server_side_apply = true
  force_conflicts   = true

  depends_on = [helm_release.argocd]
}

resource "kubectl_manifest" "workloads_project" {
  count = var.enabled ? 1 : 0

  yaml_body = replace(
    file("${path.root}/../../gitops/projects/workloads-project.yaml"),
    "<AAD_AKS_ADMINS_GROUP_OBJECT_ID>",
    local.aad_group
  )

  server_side_apply = true
  force_conflicts   = true

  depends_on = [helm_release.argocd]
}

# ── Root Application (app-of-apps Helm chart) ─────────────────────────────────

locals {
  root_app_documents = [
    for doc in split("\n---\n", local.root_app_yaml) : trimspace(doc)
    if can(regex("^apiVersion:", trimspace(doc)))
  ]
}

resource "kubectl_manifest" "root_apps" {
  for_each = var.enabled ? {
    for idx, doc in local.root_app_documents : tostring(idx) => doc
  } : {}

  yaml_body         = each.value
  server_side_apply = true
  force_conflicts   = true

  depends_on = [
    kubectl_manifest.platform_project,
    kubectl_manifest.workloads_project,
  ]
}
