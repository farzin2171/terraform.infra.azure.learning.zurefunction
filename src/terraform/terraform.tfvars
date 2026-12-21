# =============================================================================
# terraform.tfvars - Values for the variables declared in variables.tf
# =============================================================================
# Terraform loads a file named exactly `terraform.tfvars` automatically.
# Only NON-SECRET values belong here because this file is committed to git.
# Docs: https://developer.hashicorp.com/terraform/language/values/variables#variable-definitions-tfvars-files

# application_name = "aztf" # short: it ends up inside Azure resource names
# environment_name = "dev"
location         = "canadacentral"
