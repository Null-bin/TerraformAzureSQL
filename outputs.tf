output "sql_server_fqdn" {
  description = "FQDN do SQL Server (resolve para o IP privado dentro da VNet)."
  value       = azurerm_mssql_server.sqlserver.fully_qualified_domain_name
}

output "sql_database_name" {
  description = "Nome do banco de dados."
  value       = azurerm_mssql_database.db.name
}

output "private_endpoint_ip" {
  description = "IP privado do Private Endpoint."
  value       = azurerm_private_endpoint.sql.private_service_connection[0].private_ip_address
}

output "log_analytics_workspace_id" {
  description = "Workspace que recebe a auditoria do SQL."
  value       = azurerm_log_analytics_workspace.law.id
}
