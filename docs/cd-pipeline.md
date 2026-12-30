# CD pipeline guide: `terraform apply` on merge to master

This guide explains [.github/workflows/cd.yaml](../.github/workflows/cd.yaml) line by line in concept, and walks you through the one-time setup it needs. It is part of the [Learning Terraform series](../README.md).

## 1. The big picture

```
 feature branch ──PR──> develop ──PR──> master
                                          │  (merge = a push to master)
                                          ▼
                              GitHub Actions: workflow "cd"
                                          │
                       checkout → install Terraform → enable backend
                                          │
                              terraform init  (state in Azure Storage)
                                          │
                              terraform apply -auto-approve
                                          ▼
                                    Azure resources
```

**CI vs CD.** *Continuous Integration* checks code on every change (build, test, plan). *Continuous Delivery/Deployment* releases it automatically. This workflow is the **CD** half and deliberately does one thing: apply. A `plan`-on-pull-request (CI) workflow is a good next step (see section 9).

## 2. What triggers it

```yaml
on:
  push:
    branches: [master]
    paths: ['src/terraform/**', '.github/workflows/**']
```

| Situation | Runs? |
|-----------|-------|
| PR merged into `master` that changes `src/terraform/**` | Yes |
| PR merged that changes only the README or docs | No (path filter) |
| Push to `develop` or a feature branch | No |
| Direct push to `master` | Yes (so protect the branch, section 5) |

The workflow cannot be started by hand. If you want a manual "run now" button, add `workflow_dispatch:` under `on:` ([docs](https://docs.github.com/actions/managing-workflow-runs-and-deployments/managing-workflow-runs/manually-running-a-workflow)).

## 3. What each part of the workflow does

| Part | Purpose |
|------|---------|
| `permissions: contents: read` | The built-in `GITHUB_TOKEN` can only read the repo (least privilege) |
| `concurrency` | Only one apply at a time; later runs wait rather than cancel, so a running apply is never killed halfway |
| `env` | Shared settings: working directory, app and environment names, Terraform version |
| Checkout | Downloads the code onto the runner |
| Setup Terraform | Installs the Terraform CLI at the pinned version |
| Enable remote state backend | Writes `backend.tf` so CI uses remote state (see below) |
| Init and apply | Logs in to Azure through `ARM_*` variables, then runs `init` and `apply` |

### Why the "Enable remote state backend" step exists
The `backend "azurerm"` block in [versions.tf](../src/terraform/versions.tf) is commented out so you can learn locally with a local state file. A CI runner is destroyed after every run, so local state would be lost, and the next run would try to create everything again and fail with "already exists". The step writes a one-line `backend.tf` on the runner only. Terraform merges multiple `terraform {}` blocks, and the real values come from `-backend-config`.

When you move to remote state everywhere, un-comment the block in versions.tf and delete that step.

### How variables reach Terraform
| Mechanism | Example | Used for |
|-----------|---------|----------|
| `ARM_*` environment variables | `ARM_CLIENT_ID` | Logging the provider and the backend in to Azure |
| `TF_VAR_<name>` | `TF_VAR_environment_name` | Setting input variables ([docs](https://developer.hashicorp.com/terraform/language/values/variables#environment-variables)) |
| `-backend-config` flags | `key=aztf-dev` | Telling the backend where the state lives |

State for this app is stored in the blob `aztf-dev` of your state container, one blob per app and environment.

## 4. One-time setup

Run these in a terminal after `az login`. Replace the `<placeholders>`.

### 4.1 Storage for Terraform state
```bash
az group create -n <state-rg> -l canadacentral
az storage account create -n <stateaccount> -g <state-rg> -l canadacentral \
  --sku Standard_LRS --min-tls-version TLS1_2 --allow-blob-public-access false
az storage container create -n tfstate --account-name <stateaccount> --auth-mode login
```
The storage account name must be globally unique, 3 to 24 lowercase letters and digits. Keep this resource group **separate** from the one Terraform manages, or `terraform destroy` would delete your state.
Docs: [Store Terraform state in Azure Storage](https://learn.microsoft.com/azure/developer/terraform/store-state-in-azure-storage)

### 4.2 A service principal for GitHub to use
```bash
az ad sp create-for-rbac --name sp-aztf-github-cd \
  --role Contributor --scopes /subscriptions/<subscription-id>

az role assignment create --assignee <appId-from-previous-output> \
  --role "User Access Administrator" --scope /subscriptions/<subscription-id>
```
The first command prints `appId` (client ID), `password` (client secret) and `tenant`. **The password is shown only once.**

Why two roles? *Contributor* lets Terraform create resources. *User Access Administrator* is also needed because [keyvault.tf](../src/terraform/keyvault.tf) creates role assignments. You may instead grant just **Owner**. Without it you get `AuthorizationFailed` on `azurerm_role_assignment`.

Docs: [Service principal with client secret](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/guides/service_principal_client_secret) · [Azure RBAC](https://learn.microsoft.com/azure/role-based-access-control/overview)

### 4.3 GitHub variables and secret
In the repo: **Settings → Secrets and variables → Actions**.

| Kind | Name | Value |
|------|------|-------|
| Variable | `ARM_SUBSCRIPTION_ID` | Your subscription ID |
| Variable | `ARM_TENANT_ID` | `tenant` from 4.2 |
| Variable | `ARM_CLIENT_ID` | `appId` from 4.2 |
| **Secret** | `ARM_CLIENT_SECRET` | `password` from 4.2 |
| Variable | `BACKEND_RESOURCE_GROUP_NAME` | `<state-rg>` |
| Variable | `BACKEND_STORAGE_ACCOUNT_NAME` | `<stateaccount>` |
| Variable | `BACKEND_STORAGE_CONTAINER_NAME` | `tfstate` |

Only the client secret is a secret. The rest are identifiers, not credentials, so plain *variables* are fine and easier to read in logs.
Docs: [Variables](https://docs.github.com/actions/writing-workflows/choosing-what-your-workflow-does/store-information-in-variables) · [Secrets](https://docs.github.com/actions/security-for-github-actions/security-guides/using-secrets-in-github-actions)

## 5. Protect `master` (important)
The workflow uses `-auto-approve`, so **whatever reaches `master` is applied**. Make that safe by requiring review:

**Settings → Branches → Add branch ruleset (or rule) for `master`:**
- Require a pull request before merging
- Require at least 1 approval
- Block force pushes

Docs: [About protected branches](https://docs.github.com/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches)

## 6. If you already ran Terraform locally

If you created resources locally with a **local** state file, CI starts with *empty* remote state and will fail with "resource already exists". Migrate first, from `src/terraform`:

```bash
# un-comment the backend block in versions.tf, then:
terraform init -migrate-state \
  -backend-config="resource_group_name=<state-rg>" \
  -backend-config="storage_account_name=<stateaccount>" \
  -backend-config="container_name=tfstate" \
  -backend-config="key=aztf-dev"
```
Answer `yes` when asked to copy the state. The `key` **must** equal `<APPLICATION_NAME>-<ENVIRONMENT_NAME>` from the workflow (`aztf-dev`). Alternatively run `terraform destroy` locally and let CI create everything.

## 7. Your first run
1. Complete section 4 (and 6 if needed).
2. Merge a change touching `src/terraform/**` into `master`.
3. Open the repo's **Actions** tab, select the **cd** run, and open the *Terraform apply* job.
4. Expand *Terraform init and apply*. The apply output lists each resource created or changed.

## 8. Troubleshooting

| Symptom | Likely cause and fix |
|---------|----------------------|
| Workflow never starts | Merge did not touch `src/terraform/**` or `.github/workflows/**`; or you pushed to a branch other than `master` |
| `Unsupported Terraform Core version` | `TERRAFORM_VERSION` in the workflow is older than `required_version` in versions.tf |
| `Error: Failed to get existing workspaces` / storage 403 | Wrong `BACKEND_*` variables, or the service principal cannot reach the storage account |
| `AuthorizationFailed` on `azurerm_role_assignment` | Service principal lacks *User Access Administrator* or *Owner* (4.2) |
| `resource ... already exists` | Resources exist but are not in remote state; see section 6 |
| `Error acquiring the state lock` | Another run is active, or a run crashed. Wait, or `terraform force-unlock <id>` locally with the same backend config |
| `invalid client secret` | The secret expired or was copied wrong; create a new one and update the GitHub secret |
| Login uses the wrong subscription | `ARM_SUBSCRIPTION_ID` variable is missing or wrong |

## 9. Next steps (not implemented yet)
- **Plan on pull request:** a second workflow (`on: pull_request`) running `fmt -check`, `validate` and `plan`, so reviewers see the changes before merging.
- **Approval gate:** attach a GitHub [environment](https://docs.github.com/actions/managing-workflow-runs-and-deployments/managing-deployments/managing-environments-for-deployment) with required reviewers to the job.
- **Passwordless login with OIDC:** replace `ARM_CLIENT_SECRET` with a federated credential so no secret is stored or expires. See [Authenticate to Azure from GitHub Actions by OpenID Connect](https://learn.microsoft.com/azure/developer/github/connect-from-azure-openid-connect).
- **Deploy the function code:** a separate build and deploy workflow (Part 4).
- **Pin actions by commit SHA** for supply-chain safety: [Security hardening](https://docs.github.com/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions).

## 10. References
- GitHub Actions docs: <https://docs.github.com/actions>
- Workflow syntax: <https://docs.github.com/actions/writing-workflows/workflow-syntax-for-github-actions>
- hashicorp/setup-terraform: <https://github.com/hashicorp/setup-terraform>
- Automate Terraform with GitHub Actions: <https://developer.hashicorp.com/terraform/tutorials/automation/github-actions>
- azurerm backend: <https://developer.hashicorp.com/terraform/language/backend/azurerm>
- azurerm provider authentication: <https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs#authenticating-to-azure>
