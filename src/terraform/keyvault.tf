# =============================================================================
# keyvault.tf - A vault for secrets, with RBAC-based access
# =============================================================================
# Key Vault stores secrets, keys and certificates. It supports TWO permission
# models and you must choose ONE:
#   1. Access policies (legacy)      -> azurerm_key_vault_access_policy
#   2. Azure RBAC (recommended)      -> azurerm_role_assignment
# This project uses RBAC (rbac_authorization_enabled = true below), so access is
# granted with role assignments. Access policies would be ignored/rejected.
# Docs: https://learn.microsoft.com/azure/key-vault/general/rbac-guide
#       https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault
# =============================================================================

resource "azurerm_key_vault" "mainKeyvault" {
  # Key Vault names: 3-24 chars, letters/digits/hyphens, GLOBALLY unique.
  # https://learn.microsoft.com/azure/azure-resource-manager/management/resource-name-rules
  name                = "keyvault-${var.application_name}-${var.environment_name}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"

  enabled_for_disk_encryption = true

  # Use Azure RBAC instead of access policies (see header).
  rbac_authorization_enabled = true

  # LEARNING SETTINGS: short soft-delete window and no purge protection make
  # cleanup easy. In production use purge_protection_enabled = true.
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
}

# -----------------------------------------------------------------------------
# Role assignment 1: let whoever runs Terraform manage secrets in the vault.
# Without it, Terraform could create the vault but not add secrets to it later.
# "Key Vault Administrator" = full data-plane access.
# Built-in roles: https://learn.microsoft.com/azure/role-based-access-control/built-in-roles/security#key-vault-administrator
# -----------------------------------------------------------------------------
resource "azurerm_role_assignment" "terraform_user_kv_admin" {
  scope                = azurerm_key_vault.mainKeyvault.id            # WHERE the role applies
  role_definition_name = "Key Vault Administrator"                    # WHAT they can do
  principal_id         = data.azurerm_client_config.current.object_id # WHO

  # Requires the identity running Terraform to be allowed to create role
  # assignments (Owner or User Access Administrator on the scope).
  # Docs: https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment
}

# -----------------------------------------------------------------------------
# Role assignment 2: let the function app READ secrets (least privilege).
# "Key Vault Secrets User" can read secret values but not change or delete them.
# We grant it to the user-assigned identity from fn.tf, the same identity the
# function app uses for Key Vault references (key_vault_reference_identity_id).
# -----------------------------------------------------------------------------
resource "azurerm_role_assignment" "function_kv_secrets_user" {
  scope                = azurerm_key_vault.mainKeyvault.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.function_identity.principal_id
}
