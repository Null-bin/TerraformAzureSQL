variable "resource_group_name" {
  description = "Nome do Resource Group."
  type        = string
  default     = "rg-sql-sao-paulo"
}

variable "location" {
  description = "Região Azure."
  type        = string
  default     = "Brazil South"
}

variable "server_name_prefix" {
  description = "Prefixo do nome do SQL Server lógico (um sufixo aleatório garante unicidade global)."
  type        = string
  default     = "erpabc-sql"
}

variable "database_name" {
  description = "Nome do banco de dados."
  type        = string
  default     = "ERP_ABC"
}

variable "entra_admin_login" {
  description = "Nome de exibição do grupo (recomendado) ou usuário do Microsoft Entra ID que administra o SQL Server. Ex.: \"grp-sql-admins\"."
  type        = string
}

variable "entra_admin_object_id" {
  description = "Object ID do grupo/usuário do Entra ID definido em entra_admin_login."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F-]{36}$", var.entra_admin_object_id))
    error_message = "Informe o Object ID (GUID) do grupo ou usuário do Entra ID."
  }
}

variable "security_alert_emails" {
  description = "E-mails (ex.: lista do SOC) que recebem os alertas de ameaça do SQL."
  type        = list(string)

  validation {
    condition     = length(var.security_alert_emails) > 0 && alltrue([for e in var.security_alert_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "Informe ao menos um e-mail válido para os alertas de segurança."
  }
}

variable "vnet_address_space" {
  description = "Espaço de endereços da VNet que hospeda o Private Endpoint."
  type        = list(string)
  default     = ["10.20.0.0/16"]
}

variable "private_endpoint_subnet_prefix" {
  description = "Prefixo da subnet dedicada aos Private Endpoints."
  type        = string
  default     = "10.20.1.0/24"
}

variable "sku_name" {
  description = "SKU do banco. GP_S_* = General Purpose Serverless (suporta auto pause)."
  type        = string
  default     = "GP_S_Gen5_2"
}

variable "auto_pause_delay_in_minutes" {
  description = "Minutos de inatividade até pausar (somente SKUs serverless; -1 desativa)."
  type        = number
  default     = 60
}

variable "log_retention_days" {
  description = "Retenção (dias) dos logs de auditoria no Log Analytics."
  type        = number
  default     = 90
}

variable "tags" {
  description = "Tags aplicadas a todos os recursos."
  type        = map(string)
  default = {
    environment = "dev"
    workload    = "erp-abc"
    managed_by  = "terraform"
  }
}
