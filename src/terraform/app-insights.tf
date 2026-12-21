# =============================================================================
# app-insights.tf - Monitoring (logs, traces, failures) for the function app
# =============================================================================
# Application Insights collects telemetry from the function. fn.tf connects the
# function to it using this resource's connection string.
# Docs: https://learn.microsoft.com/azure/azure-monitor/app/app-insights-overview
#       https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/application_insights
# =============================================================================

# Resource address: azurerm_application_insights.application_insights
# (format: <resource type>.<local name>). Other files must use exactly this.
resource "azurerm_application_insights" "application_insights" {
  name                = "ai-${var.application_name}-${var.environment_name}"
  location            = azurerm_resource_group.main.location # reference = implicit dependency
  resource_group_name = azurerm_resource_group.main.name
  application_type    = "web"

  # TODO (next step): modern Application Insights should be "workspace-based".
  # Add an azurerm_log_analytics_workspace and set workspace_id here.
  # https://learn.microsoft.com/azure/azure-monitor/app/create-workspace-resource
}

# Outputs are printed after `terraform apply` and can be read by other tools
# (for example a CI job). Docs: https://developer.hashicorp.com/terraform/language/values/outputs
output "instrumentation_key" {
  value     = azurerm_application_insights.application_insights.instrumentation_key
  sensitive = true # hide from logs; CI logs are often widely readable
}

output "app_id" {
  value = azurerm_application_insights.application_insights.app_id
}
