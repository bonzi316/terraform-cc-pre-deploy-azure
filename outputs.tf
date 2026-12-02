output "resource_group_name" {
  value       = azurerm_resource_group.rg.name
  description = "Name of the created Azure Resource Group."
}

output "cc_managed_identity_id" {
  value       = azurerm_user_assigned_identity.cc.id
  description = "Azure resource ID of the Cloud Connector User-Assigned Managed Identity."
}

output "cc_managed_identity_name" {
  value       = azurerm_user_assigned_identity.cc.name
  description = "Name of the Cloud Connector User-Assigned Managed Identity."
}

output "cc_managed_identity_client_id" {
  value       = azurerm_user_assigned_identity.cc.client_id
  description = "Client ID of the Cloud Connector User-Assigned Managed Identity."
}

output "fa_managed_identity_id" {
  value       = var.enable_vmss ? azurerm_user_assigned_identity.fa[0].id : null
  description = "Azure resource ID of the Function App User-Assigned Managed Identity (VMSS only)."
}

output "fa_managed_identity_client_id" {
  value       = var.enable_vmss ? azurerm_user_assigned_identity.fa[0].client_id : null
  description = "Client ID of the Function App User-Assigned Managed Identity (VMSS only)."
}

output "key_vault_id" {
  value       = azurerm_key_vault.kv.id
  description = "Azure resource ID of the created Key Vault."
}

output "key_vault_name" {
  value       = azurerm_key_vault.kv.name
  description = "Final generated name of the Azure Key Vault (including random suffix)."
}

output "key_vault_uri" {
  value       = azurerm_key_vault.kv.vault_uri
  description = "Vault URI of the created Azure Key Vault."
}

output "ssh_public_key_id" {
  value       = azurerm_ssh_public_key.ssh.id
  description = "Azure resource ID of the SSH public key resource."
}

output "ssh_public_key" {
  value       = tls_private_key.ssh.public_key_openssh
  description = "Generated SSH public key in OpenSSH format."
}

output "ssh_private_key_pem" {
  value       = tls_private_key.ssh.private_key_pem
  sensitive   = true
  description = "Generated SSH private key in PEM format (sensitive)."
}
