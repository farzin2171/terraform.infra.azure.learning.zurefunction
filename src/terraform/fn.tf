# =============================================================================
# fn.tf - The Azure Function App and everything it needs to run
# =============================================================================
# An Azure Function needs four things:
#   1. a storage account   (internal bookkeeping: triggers, logs, code package)
#   2. a hosting plan      (the compute: here a small dedicated Linux VM)
#   3. the function app    (your code runs here)
#   4. an identity         (so it can reach other Azure services WITHOUT passwords)
# Docs: https://learn.microsoft.com/azure/azure-functions/functions-overview
# =============================================================================

# 1. Storage account required by the Functions runtime.
# Naming rules: 3-24 chars, lowercase letters and digits only, globally unique.
# https://learn.microsoft.com/azure/storage/common/storage-account-overview
resource "azurerm_storage_account" "functions" {
  name                     = "st${var.application_name}${var.environment_name}"
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "LRS" # cheapest: 3 copies inside one datacenter
}

# 2. The App Service plan = the compute that hosts the function.
# B1 is a small, cheap (but not free) Linux tier, fine for learning.
# Remember to `terraform destroy` when you are done to avoid charges.
# https://learn.microsoft.com/azure/azure-functions/functions-scale
resource "azurerm_service_plan" "main" {
  name                = "asp-${var.application_name}-${var.environment_name}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  os_type             = "Linux"
  sku_name            = "B1"
}

# 4. A user-assigned managed identity: an Azure-managed "service account".
# Unlike a system-assigned identity it is a separate resource, so we can give it
# permissions (see keyvault.tf) independently of the function app's lifecycle.
# https://learn.microsoft.com/entra/identity/managed-identities-azure-resources/overview
resource "azurerm_user_assigned_identity" "function_identity" {
  location            = azurerm_resource_group.main.location
  name                = "mi-${var.application_name}-${var.environment_name}-fn"
  resource_group_name = azurerm_resource_group.main.name
}

# 3. The function app itself.
# https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/linux_function_app
resource "azurerm_linux_function_app" "function_app" {
  name                = "func-${var.application_name}-${var.environment_name}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  storage_account_name       = azurerm_storage_account.functions.name
  storage_account_access_key = azurerm_storage_account.functions.primary_access_key # TODO: use managed identity instead
  service_plan_id            = azurerm_service_plan.main.id

  # Which identity is used to resolve Key Vault references like
  #   @Microsoft.KeyVault(SecretUri=https://<vault>.vault.azure.net/secrets/<name>/)
  # in app settings. Without this, Azure uses the SYSTEM-assigned identity, which
  # has no Key Vault role. Pointing at the user-assigned one (granted
  # "Key Vault Secrets User" in keyvault.tf) makes it work.
  # https://learn.microsoft.com/azure/app-service/app-service-key-vault-references
  key_vault_reference_identity_id = azurerm_user_assigned_identity.function_identity.id

  site_config {
    # Wire the app to Application Insights (defined in app-insights.tf).
    # Referencing the attribute also tells Terraform to create App Insights first.
    application_insights_key               = azurerm_application_insights.application_insights.instrumentation_key
    application_insights_connection_string = azurerm_application_insights.application_insights.connection_string

    application_stack {
      # Verify this runtime is supported by your provider version and region.
      dotnet_version = "10.0"
    }

    # Cross-Origin Resource Sharing: lets the Azure portal's "Test/Run" UI call the
    # function from the browser.
    cors {
      allowed_origins     = ["https://portal.azure.com"]
      support_credentials = true
    }
  }

  app_settings = {
    # Run the app directly from the deployed zip package (read-only, faster cold start).
    "WEBSITE_RUN_FROM_PACKAGE" = "1"
  }

  # Both identity kinds: "SystemAssigned" (created and deleted with the app)
  # and our "UserAssigned" one. Casing matters: the Azure API expects exactly
  # "SystemAssigned, UserAssigned".
  identity {
    type = "SystemAssigned, UserAssigned"
    identity_ids = [
      azurerm_user_assigned_identity.function_identity.id
    ]
  }
}
