terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~>3.100"
    }
  }
}

provider "azurerm" {
  features {}
}

# Resource Group
resource "azurerm_resource_group" "rg" {
  name     = "rg-sql-sao-paulo"
  location = "Brazil South"
}

# Azure SQL Server (nome lógico)
resource "azurerm_mssql_server" "sqlserver" {
  name                         = "erpabc-sqlserver"
  resource_group_name          = azurerm_resource_group.rg.name
  location                     = azurerm_resource_group.rg.location
  version                      = "12.0"
  administrator_login          = var.sql_admin_user
  administrator_login_password = var.sql_admin_password

  public_network_access_enabled = true
  minimum_tls_version           = "1.2"
}

# Base de Dados ERP.ABC
resource "azurerm_mssql_database" "db" {
  name           = "ERP.ABC"
  server_id      = azurerm_mssql_server.sqlserver.id
  sku_name       = "GP_Gen5_2" # General Purpose, Gen5, 2 vCores
  max_size_gb    = 32
  zone_redundant = false
  auto_pause_delay_in_minutes = 60
}

# Restrição de firewall - só Brasil (IP ranges do Brasil)
# Exemplo: inserir ranges de IP brasileiros conhecidos
resource "azurerm_mssql_firewall_rule" "allow_brazil" {
  name             = "AllowBrazil"
  server_id        = azurerm_mssql_server.sqlserver.id
  start_ip_address = "177.0.0.0"    # Início de faixa Brasil
  end_ip_address   = "177.255.255.255"  # Fim de faixa Brasil
}

# (Opcional) Private Endpoint + VNet Integration
# resource "azurerm_private_endpoint" "sql_private_endpoint" { ... }

output "sql_server_fqdn" {
  value = azurerm_mssql_server.sqlserver.fully_qualified_domain_name
}

output "sql_database_name" {
  value = azurerm_mssql_database.db.name
}
