# Terraform folder: file map

Terraform merges every `*.tf` file in this folder into one configuration. The names below are only a convention.

| File | What it contains |
|------|------------------|
| [versions.tf](versions.tf) | Terraform version, providers (`azurerm`, `random`), remote state backend, provider settings |
| [variables.tf](variables.tf) | Input variable declarations |
| [terraform.tfvars](terraform.tfvars) | Values for those variables (non-secret) |
| [main.tf](main.tf) | Resource group, random string, current-identity data source |
| [fn.tf](fn.tf) | Storage account, service plan, managed identity, function app |
| [app-insights.tf](app-insights.tf) | Application Insights and outputs |
| [keyvault.tf](keyvault.tf) | Key Vault and RBAC role assignments |

See the [project README](../../README.md) for the full tutorial: concepts, commands, and references.
