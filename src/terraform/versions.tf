# =============================================================================
# versions.tf - Terraform settings and provider configuration
# =============================================================================
# This file answers: "Which Terraform? Which providers? Where is state stored?"
#
# Docs:
#   terraform block : https://developer.hashicorp.com/terraform/language/terraform
#   providers       : https://developer.hashicorp.com/terraform/language/providers
# =============================================================================

terraform {
  # Fail early if someone runs an older Terraform CLI than we tested with.
  required_version = ">= 1.9.0"

  # A "provider" is a plugin that knows how to talk to one API (Azure, random...).
  # `terraform init` downloads each of them from the Terraform Registry.
  required_providers {
    # Creates Azure resources.
    # Registry: https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs
    # We pin an exact version so every machine and CI run behaves the same.
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.15.0"
    }

    # Generates random values (used by `random_string` in main.tf).
    # Registry: https://registry.terraform.io/providers/hashicorp/random/latest/docs
    # `~> 3.6` means ">= 3.6 and < 4.0": accept bug fixes, block breaking changes.
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state: Terraform records what it created in a "state file". Keeping it
  # in Azure Storage (not on your laptop) lets CI and teammates share it and
  # gives you locking, so two runs cannot change the same infra at once.
  #
  # The block is intentionally EMPTY ("partial configuration"): the storage
  # account / container / key are supplied at init time, e.g. by the CI pipeline:
  #   terraform init \
  #     -backend-config="resource_group_name=<rg>" \
  #     -backend-config="storage_account_name=<account>" \
  #     -backend-config="container_name=tfstate" \
  #     -backend-config="key=aztf-dev.tfstate"
  # Docs: https://developer.hashicorp.com/terraform/language/backend/azurerm
  #       https://learn.microsoft.com/azure/developer/terraform/store-state-in-azure-storage
  #   backend "azurerm" {
  #   }
}

# Provider configuration: settings for the azurerm plugin itself.
provider "azurerm" {
  # Which Azure subscription to deploy into (see variables.tf).
  subscription_id = var.subscription_id

  # `features` is mandatory for azurerm, even if empty. It tunes safety behaviours.
  features {
    resource_group {
      # LEARNING SETTING: lets `terraform destroy` delete a resource group even
      # if it still holds resources. Convenient for cleanup, dangerous in prod.
      prevent_deletion_if_contains_resources = false
    }
    key_vault {
      # LEARNING SETTING: on destroy, permanently purge the vault instead of
      # leaving it "soft-deleted" (which would block re-using the same name).
      purge_soft_delete_on_destroy = true
      # If a vault with the same name is soft-deleted, recover it on create.
      recover_soft_deleted_key_vaults = true
    }
  }
}
