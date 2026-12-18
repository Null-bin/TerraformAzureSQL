resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

locals {
  server_name   = "${var.server_name_prefix}-${random_string.suffix.result}"
  is_serverless = startswith(var.sku_name, "GP_S_")
}

# Resource Group
resource "azurerm_resource_group" "rg" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

#############################
# Rede privada
#############################
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-${local.server_name}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  address_space       = var.vnet_address_space
  tags                = var.tags
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "snet-private-endpoints"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.private_endpoint_subnet_prefix]

  # Faz o NSG valer também para o tráfego do Private Endpoint
  private_endpoint_network_policies = "Enabled"
}

# Só a própria VNet alcança o SQL (1433); o restante é negado.
resource "azurerm_network_security_group" "private_endpoints" {
  name                = "nsg-snet-private-endpoints"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags

  security_rule {
    name                       = "Allow-SQL-From-VNet"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "1433"
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Deny-All-Inbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "private_endpoints" {
  subnet_id                 = azurerm_subnet.private_endpoints.id
  network_security_group_id = azurerm_network_security_group.private_endpoints.id
}

#############################
# Azure SQL Server: sem acesso público, somente Entra ID
#############################
resource "azurerm_mssql_server" "sqlserver" {
  #checkov:skip=CKV_AZURE_24:A auditoria vai para o Log Analytics (retenção definida no workspace), não para Storage Account.
  #checkov:skip=CKV2_AZURE_2:Vulnerability Assessment exige Defender for SQL pago; habilite conforme a política da organização.
  name                = local.server_name
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  version             = "12.0"

  # Sem senha SQL: a autenticação é exclusivamente via Microsoft Entra ID,
  # o que permite MFA e Conditional Access no acesso ao banco.
  azuread_administrator {
    login_username              = var.entra_admin_login
    object_id                   = var.entra_admin_object_id
    azuread_authentication_only = true
  }

  public_network_access_enabled = false
  minimum_tls_version           = "1.2"

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

#############################
# Banco de dados
#############################
resource "azurerm_mssql_database" "db" {
  #checkov:skip=CKV_AZURE_224:Ledger é opcional e irreversível; avalie por requisito de negócio.
  #checkov:skip=CKV_AZURE_229:Zone redundancy aumenta o custo; ative em produção.
  name                        = var.database_name
  server_id                   = azurerm_mssql_server.sqlserver.id
  sku_name                    = var.sku_name
  max_size_gb                 = 32
  zone_redundant              = false
  min_capacity                = local.is_serverless ? 0.5 : null
  auto_pause_delay_in_minutes = local.is_serverless ? var.auto_pause_delay_in_minutes : null

  short_term_retention_policy {
    retention_days = 7
  }

  tags = var.tags
}

#############################
# Private Endpoint + DNS privado
#############################
resource "azurerm_private_dns_zone" "sql" {
  name                = "privatelink.database.windows.net"
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "sql" {
  name                  = "link-${azurerm_virtual_network.vnet.name}"
  resource_group_name   = azurerm_resource_group.rg.name
  private_dns_zone_name = azurerm_private_dns_zone.sql.name
  virtual_network_id    = azurerm_virtual_network.vnet.id
  tags                  = var.tags
}

resource "azurerm_private_endpoint" "sql" {
  name                = "pe-${local.server_name}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${local.server_name}"
    private_connection_resource_id = azurerm_mssql_server.sqlserver.id
    subresource_names              = ["sqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.sql.id]
  }
}

#############################
# Auditoria -> Log Analytics
#############################
resource "azurerm_log_analytics_workspace" "law" {
  name                = "log-${local.server_name}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "sql_audit" {
  name                       = "sql-audit-to-law"
  target_resource_id         = "${azurerm_mssql_server.sqlserver.id}/databases/master"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.law.id

  enabled_log {
    category = "SQLSecurityAuditEvents"
  }

  metric {
    category = "AllMetrics"
  }

  depends_on = [azurerm_mssql_database.db]
}

resource "azurerm_mssql_server_extended_auditing_policy" "audit" {
  server_id              = azurerm_mssql_server.sqlserver.id
  log_monitoring_enabled = true

  depends_on = [azurerm_monitor_diagnostic_setting.sql_audit]
}

# Alertas de ameaça (SQL injection, acesso anômalo, brute force)
resource "azurerm_mssql_server_security_alert_policy" "alerts" {
  #checkov:skip=CKV_AZURE_26:Análise estática não resolve a variável; security_alert_emails é obrigatória e validada (não aceita lista vazia).
  resource_group_name = azurerm_resource_group.rg.name
  server_name         = azurerm_mssql_server.sqlserver.name
  state               = "Enabled"

  email_addresses      = var.security_alert_emails
  email_account_admins = true
}
