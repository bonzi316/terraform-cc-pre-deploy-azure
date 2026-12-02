# ==============================================================================
# Core Azure Configuration
# ==============================================================================

variable "resource_group_name" {
  description = "Name of the Azure Resource Group to create for all Zscaler Cloud Connector prerequisites."
  type        = string
}

variable "location" {
  description = "Azure region where resources will be deployed (e.g., canadacentral, eastus)."
  type        = string
}

variable "name_prefix" {
  description = "Prefix used for naming User-Assigned Managed Identities and related resources."
  type        = string
  default     = "zscaler-cc"
}

variable "role_assignment_scope" {
  description = "RBAC scope for Managed Identity role assignments: 'subscription' or 'resource_group'."
  type        = string
  default     = "subscription"

  validation {
    condition     = contains(["subscription", "resource_group"], var.role_assignment_scope)
    error_message = "role_assignment_scope must be 'subscription' or 'resource_group'."
  }
}

variable "enable_vmss" {
  description = "Set to true if deploying Cloud Connector with Azure Virtual Machine Scale Sets (creates Function App Managed Identity and additional RBAC roles)."
  type        = bool
  default     = false
}

# ==============================================================================
# Azure Key Vault Configuration (Step 9)
# ==============================================================================

variable "key_vault_name" {
  description = "Base name for the Azure Key Vault. A random alphanumeric suffix is appended to ensure global uniqueness while staying within Azure's 24-character limit."
  type        = string

  validation {
    condition     = length(var.key_vault_name) >= 3 && can(regex("^[a-zA-Z][a-zA-Z0-9-]*$", var.key_vault_name)) && !can(regex("--", var.key_vault_name))
    error_message = "key_vault_name must be at least 3 characters, start with a letter, contain only alphanumeric characters and hyphens, and not contain consecutive hyphens."
  }
}

variable "key_vault_random_suffix_length" {
  description = "Length of the random alphanumeric suffix appended to key_vault_name (1 to 12)."
  type        = number
  default     = 6

  validation {
    condition     = var.key_vault_random_suffix_length >= 1 && var.key_vault_random_suffix_length <= 12
    error_message = "key_vault_random_suffix_length must be between 1 and 12."
  }
}

variable "key_vault_sku" {
  description = "Azure Key Vault SKU: 'standard' or 'premium'."
  type        = string
  default     = "standard"

  validation {
    condition     = contains(["standard", "premium"], var.key_vault_sku)
    error_message = "key_vault_sku must be 'standard' or 'premium'."
  }
}

variable "kv_soft_delete_retention_days" {
  description = "Number of days that items should be retained for once soft-deleted (7 to 90)."
  type        = number
  default     = 90

  validation {
    condition     = var.kv_soft_delete_retention_days >= 7 && var.kv_soft_delete_retention_days <= 90
    error_message = "kv_soft_delete_retention_days must be between 7 and 90."
  }
}

variable "kv_purge_protection_enabled" {
  description = "Enable purge protection on the Azure Key Vault. Recommended true for production; set false for ephemeral PoV/lab environments."
  type        = bool
  default     = true
}

# ==============================================================================
# Zscaler Cloud & Branch Connector Credentials (Step 10)
# Obtained from Zscaler Admin Console (Steps 1-5)
# ==============================================================================

variable "cc_api_key" {
  description = "Zscaler Cloud & Branch Connector API key (obtained from Zscaler Admin Console)."
  type        = string
  sensitive   = true
}

variable "cc_username" {
  description = "Zscaler Cloud & Branch Connector administrator username."
  type        = string
  sensitive   = true
}

variable "cc_password" {
  description = "Zscaler Cloud & Branch Connector administrator password."
  type        = string
  sensitive   = true
}

# ==============================================================================
# SSH Key Pair Configuration (Step 11)
# ==============================================================================

variable "ssh_key_name" {
  description = "Name of the Azure SSH Public Key resource."
  type        = string
  default     = "zscaler-cc-ssh"
}

variable "store_ssh_key_in_key_vault" {
  description = "If true, stores the generated SSH public and private keys as secrets in the Azure Key Vault."
  type        = bool
  default     = true
}

# ==============================================================================
# Tagging
# ==============================================================================

variable "tags" {
  description = "Common tags applied to all taggable Azure resources."
  type        = map(string)
  default     = {}
}
