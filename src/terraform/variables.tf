# =============================================================================
# variables.tf - The inputs of this configuration
# =============================================================================
# Variables make the same code reusable (dev, staging, prod). Values come from
# terraform.tfvars, -var flags, or TF_VAR_<name> environment variables.
# A variable with no `default` is REQUIRED.
# Docs: https://developer.hashicorp.com/terraform/language/values/variables
# =============================================================================

variable "application_name" {
  type        = string
  description = "The name of the application. Used as a prefix in every resource name."
}

variable "environment_name" {
  type        = string
  description = "The environment (e.g., dev, staging, prod)."
}

variable "location" {
  type        = string
  description = "The Azure region where resources will be deployed (e.g., canadacentral)."
}

variable "subscription_id" {
  description = "The Azure subscription ID."
  type        = string
  # TODO (learning note): a subscription ID is not a password, but hardcoding it
  # ties this repo to one subscription. Better: remove the default and pass it
  # with the ARM_SUBSCRIPTION_ID environment variable or a CI secret/variable.
  default = "3326e0b2-41f9-48a0-813b-8ba03c19383f"
}
