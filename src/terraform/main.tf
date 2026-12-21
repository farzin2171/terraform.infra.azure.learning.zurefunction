# =============================================================================
# main.tf - The foundation every other file builds on
# =============================================================================
# Terraform reads ALL *.tf files in this folder as one configuration, so the
# file names are only for humans. Convention: main.tf holds shared basics.
# Docs: https://developer.hashicorp.com/terraform/language/files
# =============================================================================

# A resource group is the Azure "folder" that holds everything for this app.
# Deleting it deletes everything inside it, which makes cleanup easy.
# Name example with our tfvars: "aztf-dev-rg"
# `var.xxx` reads an input variable (see variables.tf / terraform.tfvars).
# Docs: https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group
resource "azurerm_resource_group" "main" {
  name     = "${var.application_name}-${var.environment_name}-rg"
  location = var.location
}

# A random 8-character string. Some Azure names (storage accounts, key vaults)
# must be globally unique, so a random suffix helps avoid collisions.
# NOTE: it is not used yet. It is here as an exercise (see README, "Next steps").
# Terraform stores the value in state, so it stays the same between runs.
# Docs: https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/string
resource "random_string" "rg_suffix" {
  length  = 8
  special = false
  upper   = false
}

# A "data source" READS something that already exists instead of creating it.
# This one returns information about whoever is running Terraform (your user, or
# the CI service principal): tenant_id, object_id, subscription_id...
# Docs: https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/client_config
data "azurerm_client_config" "current" {}
