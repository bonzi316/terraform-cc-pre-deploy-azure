# Terraform: Zscaler Cloud Connector Azure Prerequisites

This Terraform configuration automates the **Microsoft Azure prerequisites (Steps 8–11)** required before deploying **Zscaler Cloud Connector** in Azure, as documented in the official Zscaler guide:

> **Reference:** [Deploying Zscaler Cloud Connector with Microsoft Azure](https://help.zscaler.com/zero-trust-cloud/deploying-zscaler-cloud-connector-microsoft-azure)

---

## Scope & Workflow Overview

This repository prepares your Azure environment for Zscaler Cloud Connector deployment (either standard VM or Virtual Machine Scale Sets / VMSS):

| Zscaler Guide Step | Handled By | What It Does |
| :--- | :--- | :--- |
| **Steps 1–5** | **Manual (Zscaler Admin Console)** | Complete in the Zscaler Cloud & Branch Connector Admin Console to obtain your API key, administrator username, and password. |
| **Step 8** | **This Terraform** | Creates User-Assigned Managed Identity for Cloud Connector (and optionally a Function App Managed Identity for VMSS) and assigns the required Azure RBAC roles. |
| **Step 9** | **This Terraform** | Creates an Azure Key Vault (Vault Access Policy model) and configures access policies for the deployer and the Cloud Connector Managed Identity. |
| **Step 10** | **This Terraform** | Stores the Zscaler credentials (`api-key`, `username`, `password`) as secrets in the Azure Key Vault. |
| **Step 11** | **This Terraform** | Generates a 4096-bit RSA SSH key pair, registers the public key in Azure, and optionally stores both keys in Key Vault. |

---

## Prerequisites

1. **Zscaler Admin Console (Steps 1–5)**
   Complete Steps 1 through 5 in the [Zscaler deployment documentation](https://help.zscaler.com/zero-trust-cloud/deploying-zscaler-cloud-connector-microsoft-azure) so you have:
   - `cc_api_key` — Cloud & Branch Connector API key
   - `cc_username` — Cloud & Branch Connector administrator username
   - `cc_password` — Cloud & Branch Connector administrator password

2. **Local Tooling**
   - [Terraform](https://developer.hashicorp.com/terraform/downloads) `>= 1.5.0`
   - [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli) authenticated to your target subscription (`az login` and `az account set --subscription "<SUBSCRIPTION_ID>"`)

3. **Azure Permissions**
   The Azure identity running Terraform must have permissions to create Resource Groups, Managed Identities, Key Vaults, Key Vault Secrets, SSH Public Keys, and RBAC Role Assignments (for example, **Owner**, or **Contributor** + **User Access Administrator** on the target subscription or resource group).

---

## Resources Created

### Always Created
- **Resource Group** (`azurerm_resource_group.rg`)
- **Cloud Connector Managed Identity** (`azurerm_user_assigned_identity.cc`)
  - RBAC role: `Network Contributor` (scoped to `subscription` or `resource_group`)
- **Azure Key Vault** (`azurerm_key_vault.kv`)
  - Uses the **Vault Access Policy** model (`enable_rbac_authorization = false`) with `enabled_for_template_deployment = true`
  - Appends a random alphanumeric suffix to `key_vault_name` to guarantee global uniqueness within Azure's 24-character limit
  - Access policy for the Terraform deployer (`Get`, `List`, `Set`, `Delete`, `Recover`, `Purge`)
  - Access policy for the Cloud Connector Managed Identity (`Get`, `List`)
- **Key Vault Secrets**
  - `api-key`
  - `username`
  - `password`
- **SSH Key Pair**
  - 4096-bit RSA key (`tls_private_key.ssh`)
  - Azure SSH Public Key resource (`azurerm_ssh_public_key.ssh`)
  - Optional Key Vault secrets: `ssh-private-key` and `ssh-public-key` (when `store_ssh_key_in_key_vault = true`)

### Created When `enable_vmss = true`
- **Additional Cloud Connector MI RBAC Roles**
  - `Monitoring Metrics Publisher`
  - `Storage Queue Data Contributor`
- **Function App Managed Identity** (`azurerm_user_assigned_identity.fa`)
  - `Network Contributor`
  - `Virtual Machine Contributor`
  - `Monitoring Contributor`
  - `Managed Identity Operator`
  - `Storage Blob Data Reader`

---

## Quick Start

1. **Clone the repository**
   ```bash
   git clone <your-repo-url>
   cd terraform-cc-pre-deploy-azure
   ```

2. **Authenticate to Azure**
   ```bash
   az login
   az account set --subscription "<YOUR_SUBSCRIPTION_ID>"
   ```

3. **Create your `terraform.tfvars` file**
   Copy the example file and populate your Azure settings and Zscaler credentials from Steps 1–5:
   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```
   > **Note:** `terraform.tfvars` is ignored by `.gitignore` so your Zscaler credentials are never committed to Git.

4. **Initialize, Plan, and Apply**
   ```bash
   terraform init
   terraform plan -out=tfplan
   terraform apply tfplan
   ```

5. **Retrieve Outputs for Cloud Connector Deployment**
   After `terraform apply` completes, use the outputs (such as `key_vault_name`, `cc_managed_identity_id`, and `ssh_public_key_id`) when deploying Zscaler Cloud Connector via the Azure Marketplace or Zscaler's deployment templates.

---

## Extracting the SSH Key

`terraform apply` does **not** write a `.pem` or `.pub` file to your local disk automatically. The generated 4096-bit RSA key pair is stored in:

- **Azure SSH Public Key resource** (`ssh_key_name`) in your Resource Group (public key)
- **Azure Key Vault secrets** `ssh-private-key` and `ssh-public-key` (when `store_ssh_key_in_key_vault = true`)
- **Terraform state** (accessible via `terraform output`)

### Option 1: Extract from Terraform Outputs

**Linux / macOS (Bash):**
```bash
terraform output -raw ssh_private_key_pem > zscc-ssh-key.pem
chmod 600 zscc-ssh-key.pem

# Optional: extract the public key as well
terraform output -raw ssh_public_key > zscc-ssh-key.pub
```

**Windows (PowerShell):**
```powershell
terraform output -raw ssh_private_key_pem | Set-Content -Path .\zscc-ssh-key.pem -NoNewline

# Optional: extract the public key as well
terraform output -raw ssh_public_key | Set-Content -Path .\zscc-ssh-key.pub -NoNewline
```

### Option 2: Extract Directly from Azure Key Vault

If you don't have local access to the Terraform state (or want to retrieve the key later from another machine), pull it from Azure Key Vault using the Azure CLI:

**Linux / macOS (Bash):**
```bash
KV_NAME=$(terraform output -raw key_vault_name) # or set your Key Vault name directly
az keyvault secret show --vault-name "$KV_NAME" --name ssh-private-key --query value -o tsv > zscc-ssh-key.pem
chmod 600 zscc-ssh-key.pem
```

**Windows (PowerShell):**
```powershell
$kvName = terraform output -raw key_vault_name # or set your Key Vault name directly
az keyvault secret show --vault-name $kvName --name ssh-private-key --query value -o tsv | Set-Content -Path .\zscc-ssh-key.pem -NoNewline
```

> **Note:** `*.pem` and `*.pub` files are excluded by `.gitignore` so exported keys are never accidentally committed to Git.

---

## Inputs

| Name | Description | Type | Default | Required |
| :--- | :--- | :--- | :--- | :---: |
| `resource_group_name` | Name of the Azure Resource Group to create for all prerequisites. | `string` | n/a | yes |
| `location` | Azure region where resources will be deployed (e.g., `canadacentral`, `eastus`). | `string` | n/a | yes |
| `key_vault_name` | Base name for the Azure Key Vault (random suffix appended; final name <= 24 chars). | `string` | n/a | yes |
| `cc_api_key` | Zscaler Cloud & Branch Connector API key (sensitive). | `string` | n/a | yes |
| `cc_username` | Zscaler Cloud & Branch Connector administrator username (sensitive). | `string` | n/a | yes |
| `cc_password` | Zscaler Cloud & Branch Connector administrator password (sensitive). | `string` | n/a | yes |
| `name_prefix` | Prefix used for Managed Identity names. | `string` | `"zscaler-cc"` | no |
| `role_assignment_scope` | Scope for RBAC role assignments: `"subscription"` or `"resource_group"`. | `string` | `"subscription"` | no |
| `enable_vmss` | Create Function App MI and additional RBAC roles for VMSS deployments. | `bool` | `false` | no |
| `key_vault_random_suffix_length` | Length of the random alphanumeric suffix appended to `key_vault_name` (1–12). | `number` | `6` | no |
| `key_vault_sku` | Azure Key Vault SKU: `"standard"` or `"premium"`. | `string` | `"standard"` | no |
| `kv_soft_delete_retention_days` | Soft-delete retention period in days (7–90). | `number` | `90` | no |
| `kv_purge_protection_enabled` | Enable Key Vault purge protection (`true` recommended for production). | `bool` | `true` | no |
| `ssh_key_name` | Name of the Azure SSH Public Key resource. | `string` | `"zscaler-cc-ssh"` | no |
| `store_ssh_key_in_key_vault` | Store the generated SSH public and private keys in Key Vault. | `bool` | `true` | no |
| `tags` | Common tags applied to all taggable Azure resources. | `map(string)` | `{}` | no |

---

## Outputs

| Name | Description | Sensitive |
| :--- | :--- | :---: |
| `resource_group_name` | Name of the created Azure Resource Group. | no |
| `cc_managed_identity_id` | Azure resource ID of the Cloud Connector Managed Identity. | no |
| `cc_managed_identity_name` | Name of the Cloud Connector Managed Identity. | no |
| `cc_managed_identity_client_id` | Client ID of the Cloud Connector Managed Identity. | no |
| `fa_managed_identity_id` | Azure resource ID of the Function App Managed Identity (`null` if `enable_vmss = false`). | no |
| `fa_managed_identity_client_id` | Client ID of the Function App Managed Identity (`null` if `enable_vmss = false`). | no |
| `key_vault_id` | Azure resource ID of the created Key Vault. | no |
| `key_vault_name` | Final generated name of the Azure Key Vault (including random suffix). | no |
| `key_vault_uri` | Vault URI of the created Azure Key Vault. | no |
| `ssh_public_key_id` | Azure resource ID of the SSH public key resource. | no |
| `ssh_public_key` | Generated SSH public key in OpenSSH format. | no |
| `ssh_private_key_pem` | Generated SSH private key in PEM format. | **yes** |

---

## Security Considerations

- **Terraform State Sensitivity:** Because this configuration writes Zscaler credentials to Key Vault and generates an SSH private key via `tls_private_key`, **your Terraform state file contains sensitive values in plaintext**. Never commit `*.tfstate` files to Git. For team or production usage, configure an encrypted remote backend (such as Azure Storage with encryption and RBAC).
- **Key Vault Network Access:** `public_network_access_enabled` is set to `true` with `default_action = "Allow"` to simplify initial deployment. For production environments, restrict `network_acls` to trusted IP ranges/subnets or use Azure Private Endpoints.
- **Purge Protection:** Keep `kv_purge_protection_enabled = true` in production to prevent permanent accidental deletion of secrets. Set it to `false` only in temporary lab/PoV environments where you want to cleanly destroy and recreate resources.

---

## Cleanup

To remove all created Azure resources:

```bash
terraform destroy
```

> **Note:** If `kv_purge_protection_enabled = true`, the Key Vault will enter a soft-deleted state for `kv_soft_delete_retention_days` and cannot be immediately purged. Because this configuration appends a random suffix to the Key Vault name, subsequent deployments will not collide with soft-deleted vaults.

---

## License

This project is licensed under the **Apache License 2.0** — see the [LICENSE](LICENSE) file for details.

