# TerraformAzureSQL: Azure SQL privado com autenticação só pelo Entra ID

[![terraform-ci](https://github.com/Null-bin/TerraformAzureSQL/actions/workflows/terraform-ci.yml/badge.svg)](https://github.com/Null-bin/TerraformAzureSQL/actions/workflows/terraform-ci.yml)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)

Provisiona um **Azure SQL Database** (ERP.ABC) em **Brazil South** seguindo Zero Trust: sem acesso público, sem senha SQL, auditoria centralizada e alertas de ameaça.

## Arquitetura

```mermaid
flowchart LR
  U[Usuário / App<br/>na VNet] -->|Entra ID + MFA<br/>Conditional Access| PE[Private Endpoint<br/>snet-private-endpoints]
  PE --> SQL[(Azure SQL<br/>public access OFF)]
  DNS[Private DNS<br/>privatelink.database.windows.net] -.-> PE
  SQL -->|SQLSecurityAuditEvents| LAW[Log Analytics]
  SQL -->|Threat alerts| SOC[E-mail do SOC]
```

## O que é criado

| Recurso | Detalhe |
|---|---|
| SQL Server lógico | `public_network_access_enabled = false`, TLS 1.2, identidade gerenciada |
| **Autenticação** | **Somente Microsoft Entra ID** (`azuread_authentication_only = true`), sem login/senha SQL |
| Banco `ERP_ABC` | General Purpose **Serverless** (`GP_S_Gen5_2`) com auto pause de 60 min |
| Private Endpoint + Private DNS | O FQDN resolve para IP privado dentro da VNet |
| NSG da subnet do PE | Só a própria VNet acessa a porta 1433 |
| Auditoria | `SQLSecurityAuditEvents` vão para o Log Analytics (90 dias) |
| Alertas de ameaça | SQL injection, brute force e acesso anômalo vão para `security_alert_emails` |

## O que mudou em relação à versão anterior

| Antes | Agora |
|---|---|
| Senha `P@ssword123456!` como default | Sem senha: só Entra ID (habilita MFA e Conditional Access) |
| Acesso público + firewall `177.0.0.0/8` | Acesso público **desligado**, Private Endpoint |
| `auto_pause` em SKU provisionada (inválido) | SKU serverless `GP_S_Gen5_2` |
| Outputs duplicados (`terraform validate` falhava) | Corrigido |
| Nome fixo `erpabc-sqlserver` (colide globalmente) | Sufixo aleatório |
| Conditional Access **bloqueava** quem estava **no** Brasil | Bloqueia tudo **exceto** o Brasil, com escopo no app Azure SQL Database |

## Como usar

```bash
cp terraform.tfvars.example terraform.tfvars
# Preencha entra_admin_login, entra_admin_object_id e security_alert_emails
terraform init
terraform plan
terraform apply
```

Para obter o Object ID do grupo administrador:

```bash
az ad group show --group grp-sql-admins --query id -o tsv
```

Conecte de dentro da VNet (VM, VPN ou ExpressRoute) usando **Microsoft Entra MFA** no SSMS ou no Azure Data Studio.

## Conditional Access

O arquivo [`conditional-access.json`](conditional-access.json) é um modelo de política para o Microsoft Graph (`POST /identity/conditionalAccess/policies`). Ele bloqueia o acesso ao **Azure SQL Database** de fora do Named Location "Brasil".

Ele começa em **report-only** (`enabledForReportingButNotEnforced`): valide no log de sign-ins antes de ativar e mantenha uma conta break-glass excluída.

## CI/CD

Cada push e PR executa `terraform fmt`, `validate` e **Checkov**, com os resultados publicados no GitHub Code Scanning (SARIF). O Dependabot atualiza providers e actions.

## Licença

[MIT](LICENSE)
