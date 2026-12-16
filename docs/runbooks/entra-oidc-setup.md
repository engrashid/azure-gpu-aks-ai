# Runbook: Entra ID OIDC Setup for Envoy Gateway

One-time procedure to register a Microsoft Entra ID application used by Envoy Gateway's `SecurityPolicy` to protect Open WebUI (`https://chat.<public_domain>`) at the Gateway API edge.

---

## Overview

Envoy Gateway enforces OIDC authentication natively before any browser packet reaches Open WebUI — replacing `oauth2-proxy`, `ingress-nginx`, and Application Gateway/AGIC.

Terraform (`terraform/layer2-ephemeral/modules/workload-secrets`) automatically rotates/generates the client secret on this app registration and writes `Secret/entra-oidc-secret` into the `ai-chat` namespace during `terraform apply`.

---

## Step 1 — Register the Entra ID Application

```bash
PUBLIC_DOMAIN="example.com"
APP_NAME="envoy-gateway-qwen-oidc"

APP_JSON=$(az ad app create \
  --display-name "${APP_NAME}" \
  --sign-in-audience AzureADMyOrg \
  --web-redirect-uris "https://chat.${PUBLIC_DOMAIN}/oauth2/callback" \
  --output json)

ENTRA_OIDC_CLIENT_ID=$(echo "${APP_JSON}" | jq -r '.appId')
ENTRA_OIDC_APP_OBJECT_ID=$(echo "${APP_JSON}" | jq -r '.id')

az ad sp create --id "${ENTRA_OIDC_CLIENT_ID}" > /dev/null

echo "entra_oidc_client_id     = \"${ENTRA_OIDC_CLIENT_ID}\""
echo "entra_oidc_app_object_id = \"${ENTRA_OIDC_APP_OBJECT_ID}\""
```

Paste both values into `terraform/layer2-ephemeral/terraform.tfvars`.

---

## Step 2 — Optional: Restrict Sign-in to Specific Users or Groups

To require explicit user/group assignment on the Enterprise Application:

```bash
SP_OBJECT_ID=$(az ad sp show --id "${ENTRA_OIDC_CLIENT_ID}" --query id -o tsv)
az ad sp update --id "${SP_OBJECT_ID}" --set appRoleAssignmentRequired=true
```

Then assign your Layer 1 security groups (`aks-<prefix>-admins` or `aks-<prefix>-vllm-readers`) under **Enterprise Applications -> Users and groups** in the Entra portal.

---

## Step 3 — Verify SSO After Layer 2 Apply

```bash
# Confirm Envoy Gateway accepted the SecurityPolicy
kubectl get securitypolicy -n ai-chat

# Unauthenticated curl must return 302 Redirect to login.microsoftonline.com
curl -I "https://chat.${PUBLIC_DOMAIN}/"
```

---

## Secret Rotation

Terraform creates `azuread_application_password.entra_oidc` with Entra ID's standard 2-year lifetime. To rotate it early:

```bash
terraform -chdir=terraform/layer2-ephemeral apply \
  -replace='module.workload_secrets.azuread_application_password.entra_oidc[0]' \
  -replace='module.workload_secrets.kubernetes_secret_v1.entra_oidc[0]'
```
