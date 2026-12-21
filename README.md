# Learning Terraform on Azure: Part 1, Your first infrastructure

> **Series goal:** learn Infrastructure as Code (IaC) with Terraform on Azure, then automate it with a CI/CD pipeline on GitHub Actions.
>
> | Part | Topic | Status |
> |------|-------|--------|
> | **1** | Terraform basics: an Azure Function, Key Vault, monitoring (this repo) | You are here |
> | 2 | Remote state in Azure Storage + running Terraform from the command line against it | Planned |
> | 3 | CD with GitHub Actions: `terraform apply` on merge to `master` ([cd.yaml](.github/workflows/cd.yaml), guide: [docs/cd-pipeline.md](docs/cd-pipeline.md)); `plan` on pull request still to do | Apply workflow written |
> | 4 | Deploying the function code itself | Planned |

---

## 1. What is Terraform?

Terraform lets you **describe** the cloud resources you want in text files (HCL language) and then **creates, changes or deletes** them for you. This is *declarative*: you write the desired end state and Terraform works out the steps.

Why bother instead of clicking in the Azure portal?

- **Repeatable:** the same code builds dev, staging and prod.
- **Reviewable:** changes go through git pull requests.
- **Documented:** the code *is* the documentation of what exists.
- **Disposable:** `terraform destroy` removes everything, so there is no forgotten cost.

References: [What is Terraform](https://developer.hashicorp.com/terraform/intro) · [Tutorials](https://developer.hashicorp.com/terraform/tutorials/azure-get-started)

## 2. What this project builds

```
Resource group  aztf-dev-rg
├── Storage account          staztfdev           (Functions runtime needs it)
├── App Service plan         asp-aztf-dev        (Linux B1: the compute)
├── Function app             func-aztf-dev       (.NET, runs your code)
├── Managed identity         mi-aztf-dev-fn      (passwordless identity)
├── Application Insights     ai-aztf-dev         (logs and telemetry)
└── Key Vault                keyvault-aztf-dev   (secrets)
      ├── Role: Terraform user  -> Key Vault Administrator
      └── Role: function identity -> Key Vault Secrets User
```

How the pieces connect:

```
function app ──uses──> storage account
     │ ───runs on───> service plan
     │ ───reports to> Application Insights
     └──identity────> managed identity ──"Secrets User" role──> Key Vault
```

## 3. Project layout

```
.
├── .github/workflows/cd.yaml   CD pipeline: terraform apply on merge to master
├── docs/cd-pipeline.md         full guide to the pipeline and its one-time setup
├── .gitignore                  keeps state, plans and plugins out of git
├── README.md                   this tutorial
└── src/terraform/
    ├── versions.tf             Terraform + provider versions, backend
    ├── variables.tf            inputs
    ├── terraform.tfvars        input values
    ├── main.tf                 resource group, random string, current client
    ├── fn.tf                   function app and its dependencies
    ├── app-insights.tf         monitoring and outputs
    └── keyvault.tf             key vault and permissions
```

Every `.tf` file has a header comment explaining its purpose. Read them in this order: `versions.tf` → `variables.tf` → `main.tf` → `app-insights.tf` → `fn.tf` → `keyvault.tf`.

## 4. Core concepts (with where to see them in this repo)

| Concept | Meaning | Example here |
|---------|---------|--------------|
| **Provider** | Plugin that talks to an API | `azurerm`, `random` in [versions.tf](src/terraform/versions.tf) |
| **Resource** | Something Terraform creates and manages | `azurerm_resource_group.main` in [main.tf](src/terraform/main.tf) |
| **Data source** | Reads something that already exists | `data.azurerm_client_config.current` |
| **Variable** | An input | [variables.tf](src/terraform/variables.tf) |
| **Output** | A value printed or exported after apply | [app-insights.tf](src/terraform/app-insights.tf) |
| **Reference** | Using one resource's attribute in another; this also sets creation order | `azurerm_resource_group.main.name` |
| **State** | Terraform's record of what it created | the `backend "azurerm"` block |
| **Plan** | Preview of what will change | `terraform plan` |

A resource's address is `<type>.<local name>`, for example `azurerm_application_insights.application_insights`. A typo in an address (a bug fixed in this commit: `...main` instead of `...application_insights`) makes the plan fail.

References: [Configuration language](https://developer.hashicorp.com/terraform/language) · [Resources](https://developer.hashicorp.com/terraform/language/resources) · [State](https://developer.hashicorp.com/terraform/language/state) · [azurerm provider docs](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs)

## 5. Security concepts used here

### Managed identities (no passwords)
The function app gets an identity that Azure manages. Instead of storing a Key Vault password, we give that identity a **role**. The function app has two identities:

- *System-assigned:* tied to the app's lifetime.
- *User-assigned* (`mi-aztf-dev-fn`): a standalone resource that we give permissions to.

`key_vault_reference_identity_id` tells the app to use the user-assigned one when resolving Key Vault references in app settings.

[Managed identities overview](https://learn.microsoft.com/entra/identity/managed-identities-azure-resources/overview) · [Key Vault references](https://learn.microsoft.com/azure/app-service/app-service-key-vault-references)

### Key Vault: RBAC vs access policies
A vault uses **one** permission model. We chose **Azure RBAC** (`rbac_authorization_enabled = true`), so permissions are `azurerm_role_assignment` resources of the form *who + what role + on which scope*. The older `azurerm_key_vault_access_policy` does not work with an RBAC vault.

We follow **least privilege**: Terraform's identity manages the vault (`Key Vault Administrator`) but the function can only read secrets (`Key Vault Secrets User`).

[Key Vault RBAC guide](https://learn.microsoft.com/azure/key-vault/general/rbac-guide) · [Built-in roles](https://learn.microsoft.com/azure/role-based-access-control/built-in-roles)

## 6. Prerequisites

1. An Azure subscription where you can create resources **and role assignments** (Owner, or Contributor plus User Access Administrator).
2. [Terraform CLI](https://developer.hashicorp.com/terraform/install) 1.9 or newer: `terraform version`
3. [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli): `az login`
4. Git.

## 7. Running it locally

```bash
az login                                    # authenticate; Terraform reuses this login
az account set --subscription "<id>"

cd src/terraform
terraform init                              # download providers, set up the backend
terraform fmt                               # auto-format the code
terraform validate                          # check syntax and references
terraform plan -out tfplan                  # PREVIEW changes (changes nothing)
terraform apply tfplan                      # create the resources
terraform destroy                           # delete everything when you finish learning
```

> **About the backend.** [versions.tf](src/terraform/versions.tf) declares an *empty* `backend "azurerm" {}`. Until you pass the storage details (`-backend-config=...`, see the comment in that file) `terraform init` will ask for them. To experiment locally first, you can temporarily remove the `backend` block, which keeps state in a local file (git-ignored). Part 2 covers this properly.

The everyday loop is: **write → `fmt` → `validate` → `plan` → read the plan → `apply`.** Always read the plan. `+` is create, `~` is change in place, `-/+` is destroy and recreate, `-` is destroy.

References: [Core workflow](https://developer.hashicorp.com/terraform/intro/core-workflow) · [CLI commands](https://developer.hashicorp.com/terraform/cli/commands)

## 8. CD pipeline (Part 3)

[.github/workflows/cd.yaml](.github/workflows/cd.yaml) runs `terraform apply` automatically when a pull request is merged into `master` (and the merge touched `src/terraform/**` or the workflow). It is heavily commented.

```
PR merged to master → checkout → install Terraform → enable remote state → terraform init → terraform apply
```

**Read the full guide: [docs/cd-pipeline.md](docs/cd-pipeline.md).** It covers:
- how each part of the workflow works and why;
- the one-time setup: state storage, a service principal, GitHub variables and secret;
- protecting `master`, because the pipeline applies with `-auto-approve`;
- migrating state if you already ran Terraform locally;
- troubleshooting.

> **Important:** the pipeline will not work until the setup in the guide is done. It also needs remote state: it enables the backend itself in CI, because [versions.tf](src/terraform/versions.tf) has the backend commented out for local learning.

Still to do in later parts: `plan` on pull request, an approval gate, OIDC login instead of a client secret, and deploying the function code.

Read ahead: [GitHub Actions](https://docs.github.com/actions) · [Workflow syntax](https://docs.github.com/actions/writing-workflows/workflow-syntax-for-github-actions) · [Azure login action + OIDC](https://learn.microsoft.com/azure/developer/github/connect-from-azure-openid-connect) · [setup-terraform action](https://github.com/hashicorp/setup-terraform) · [Automating Terraform](https://developer.hashicorp.com/terraform/tutorials/automation/github-actions)

## 9. Things to verify and improve (homework)

Items marked **verify** I could not confirm by running the code, so check them.

- [ ] **Verify:** that `azurerm` `5.15.0` exists and `dotnet_version = "10.0"` is supported ([provider releases](https://github.com/hashicorp/terraform-provider-azurerm/releases)). If `terraform init` cannot find the version, adjust it.
- [ ] **Globally unique names.** Storage account and Key Vault names must be unique across Azure. Use `random_string.rg_suffix.result` in the names. ([naming rules](https://learn.microsoft.com/azure/azure-resource-manager/management/resource-name-rules))
- [ ] Remove the hardcoded default of `subscription_id` in [variables.tf](src/terraform/variables.tf).
- [ ] Add an `azurerm_log_analytics_workspace` and make Application Insights workspace-based.
- [ ] Replace the storage access key with identity-based storage access.
- [ ] Re-enable safety settings for production: `purge_protection_enabled = true`, `prevent_deletion_if_contains_resources = true`.
- [ ] Add tags to all resources (`tags = { environment = var.environment_name }`).
- [ ] Commit `.terraform.lock.hcl` after the first `terraform init`.

## 10. Troubleshooting

| Symptom | Likely cause |
|---------|--------------|
| `Reference to undeclared resource` | Typo in a resource address, e.g. `azurerm_application_insights.main` |
| `AuthorizationFailed` on role assignment | Your identity cannot create role assignments (needs Owner or User Access Administrator) |
| `StorageAccountAlreadyTaken` / `VaultAlreadyExists` | Name not globally unique; add a random suffix |
| `Failed to query available provider packages` | Provider version does not exist or no network access |
| `Error acquiring the state lock` | Another run is in progress, or a previous one crashed |

## 11. Reference index

- Terraform language: <https://developer.hashicorp.com/terraform/language>
- Terraform Azure tutorials: <https://developer.hashicorp.com/terraform/tutorials/azure-get-started>
- azurerm provider: <https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs>
- Azure Functions: <https://learn.microsoft.com/azure/azure-functions/>
- Azure Key Vault: <https://learn.microsoft.com/azure/key-vault/>
- Application Insights: <https://learn.microsoft.com/azure/azure-monitor/app/app-insights-overview>
- Terraform state in Azure Storage: <https://learn.microsoft.com/azure/developer/terraform/store-state-in-azure-storage>
- GitHub Actions: <https://docs.github.com/actions>
- Azure Naming rules: <https://learn.microsoft.com/azure/azure-resource-manager/management/resource-name-rules>
- Azure Cloud Adoption Framework naming and tagging: <https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming>
