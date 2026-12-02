# ==============================================================================
# Zscaler Cloud Connector - Azure Pre-Deployment Prerequisites
# ==============================================================================
# Automates Azure prerequisite Steps 8 through 11 from:
# https://help.zscaler.com/zero-trust-cloud/deploying-zscaler-cloud-connector-microsoft-azure
#
# Prerequisites: Steps 1 through 5 must be completed in the Zscaler Cloud &
# Branch Connector Admin Console prior to running this configuration.
# ==============================================================================

data "azurerm_subscription" "current" {}
data "azurerm_client_config" "current" {}

# ------------------------------------------------------------------------------
# Resource Group
# ------------------------------------------------------------------------------
resource "azurerm_resource_group" "rg" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

# ------------------------------------------------------------------------------
# Step 8: User-Assigned Managed Identities & RBAC Role Assignments
# ------------------------------------------------------------------------------
resource "azurerm_user_assigned_identity" "cc" {
  name                = "${var.name_prefix}-cc-mi"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags
}

# Additional Function App Managed Identity (required only for VMSS deployments)
resource "azurerm_user_assigned_identity" "fa" {
  count               = var.enable_vmss ? 1 : 0
  name                = "${var.name_prefix}-fa-mi"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags
}

locals {
  role_scope = var.role_assignment_scope == "subscription" ? data.azurerm_subscription.current.id : azurerm_resource_group.rg.id
}

# Cloud Connector Managed Identity RBAC roles
resource "azurerm_role_assignment" "cc_network_contributor" {
  scope                = local.role_scope
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.cc.principal_id
}

resource "azurerm_role_assignment" "cc_metrics_publisher" {
  count                = var.enable_vmss ? 1 : 0
  scope                = local.role_scope
  role_definition_name = "Monitoring Metrics Publisher"
  principal_id         = azurerm_user_assigned_identity.cc.principal_id
}

resource "azurerm_role_assignment" "cc_storage_queue_data_contributor" {
  count                = var.enable_vmss ? 1 : 0
  scope                = local.role_scope
  role_definition_name = "Storage Queue Data Contributor"
  principal_id         = azurerm_user_assigned_identity.cc.principal_id
}

# Function App Managed Identity RBAC roles (VMSS deployments only)
resource "azurerm_role_assignment" "fa_network_contributor" {
  count                = var.enable_vmss ? 1 : 0
  scope                = local.role_scope
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.fa[0].principal_id
}

resource "azurerm_role_assignment" "fa_virtual_machine_contributor" {
  count                = var.enable_vmss ? 1 : 0
  scope                = local.role_scope
  role_definition_name = "Virtual Machine Contributor"
  principal_id         = azurerm_user_assigned_identity.fa[0].principal_id
}

resource "azurerm_role_assignment" "fa_monitoring_contributor" {
  count                = var.enable_vmss ? 1 : 0
  scope                = local.role_scope
  role_definition_name = "Monitoring Contributor"
  principal_id         = azurerm_user_assigned_identity.fa[0].principal_id
}

resource "azurerm_role_assignment" "fa_managed_identity_operator" {
  count                = var.enable_vmss ? 1 : 0
  scope                = local.role_scope
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.fa[0].principal_id
}

resource "azurerm_role_assignment" "fa_storage_blob_data_reader" {
  count                = var.enable_vmss ? 1 : 0
  scope                = local.role_scope
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.fa[0].principal_id
}

# ------------------------------------------------------------------------------
# Step 9: Azure Key Vault (Vault Access Policy Model)
# ------------------------------------------------------------------------------
resource "random_string" "kv_suffix" {
  length  = var.key_vault_random_suffix_length
  lower   = true
  upper   = false
  numeric = true
  special = false
}

locals {
  # Ensure final Key Vault name is <= 24 chars and never contains consecutive hyphens:
  # <base-truncated-without-trailing-hyphen>-<random-suffix>
  kv_base_max_len      = 24 - 1 - var.key_vault_random_suffix_length
  kv_base_truncated    = trimsuffix(substr(var.key_vault_name, 0, local.kv_base_max_len), "-")
  key_vault_name_final = "${local.kv_base_truncated}-${random_string.kv_suffix.result}"
}

resource "azurerm_key_vault" "kv" {
  name                       = local.key_vault_name_final
  location                   = azurerm_resource_group.rg.location
  resource_group_name        = azurerm_resource_group.rg.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = var.key_vault_sku
  soft_delete_retention_days = var.kv_soft_delete_retention_days
  purge_protection_enabled   = var.kv_purge_protection_enabled

  enable_rbac_authorization       = false
  enabled_for_template_deployment = true

  # Note: Public network access is enabled by default for initial deployment.
  # Restrict network_acls or configure Private Endpoints for production use.
  public_network_access_enabled = true

  network_acls {
    default_action = "Allow"
    bypass         = "AzureServices"
  }

  tags = var.tags
}

# Access policy for the Terraform deployer — required to manage secrets in Key Vault
resource "azurerm_key_vault_access_policy" "deployer" {
  key_vault_id = azurerm_key_vault.kv.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = data.azurerm_client_config.current.object_id

  secret_permissions = [
    "Get",
    "List",
    "Set",
    "Delete",
    "Recover",
    "Purge",
  ]
}

# Access policy for the Cloud Connector Managed Identity — read-only access to secrets
resource "azurerm_key_vault_access_policy" "cc" {
  key_vault_id = azurerm_key_vault.kv.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = azurerm_user_assigned_identity.cc.principal_id

  secret_permissions = [
    "Get",
    "List",
  ]
}

# ------------------------------------------------------------------------------
# Step 10: Key Vault Secrets (Zscaler Cloud Connector Credentials)
# ------------------------------------------------------------------------------
# Wait for Key Vault access policy propagation before creating secrets
resource "time_sleep" "wait_for_kv_policies" {
  depends_on = [
    azurerm_key_vault_access_policy.deployer,
    azurerm_key_vault_access_policy.cc,
  ]
  create_duration = "30s"
}

resource "azurerm_key_vault_secret" "cc_api_key" {
  name         = "api-key"
  value        = var.cc_api_key
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [time_sleep.wait_for_kv_policies]
}

resource "azurerm_key_vault_secret" "cc_username" {
  name         = "username"
  value        = var.cc_username
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [time_sleep.wait_for_kv_policies]
}

resource "azurerm_key_vault_secret" "cc_password" {
  name         = "password"
  value        = var.cc_password
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [time_sleep.wait_for_kv_policies]
}

# ------------------------------------------------------------------------------
# Step 11: SSH Key Pair
# ------------------------------------------------------------------------------
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "azurerm_ssh_public_key" "ssh" {
  name                = var.ssh_key_name
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  public_key          = tls_private_key.ssh.public_key_openssh
  tags                = var.tags
}

# Optionally store generated SSH keys as secrets in Key Vault
resource "azurerm_key_vault_secret" "ssh_private_key" {
  count        = var.store_ssh_key_in_key_vault ? 1 : 0
  name         = "ssh-private-key"
  value        = tls_private_key.ssh.private_key_pem
  key_vault_id = azurerm_key_vault.kv.id
  content_type = "application/x-pem-file"
  depends_on   = [time_sleep.wait_for_kv_policies]
}

resource "azurerm_key_vault_secret" "ssh_public_key" {
  count        = var.store_ssh_key_in_key_vault ? 1 : 0
  name         = "ssh-public-key"
  value        = tls_private_key.ssh.public_key_openssh
  key_vault_id = azurerm_key_vault.kv.id
  content_type = "text/plain"
  depends_on   = [time_sleep.wait_for_kv_policies]
}
