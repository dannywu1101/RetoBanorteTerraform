# Cloud SQL para PostgreSQL (paso 5 del Diagrama 3): solo IP privada, cifrado
# con llave propia, respaldos diarios con recuperación a cualquier minuto y,
# en prod, alta disponibilidad y réplica en us-east4.

locals {
  name = var.name_suffix == "" ? "bnt-${var.env}-app-sql" : "bnt-${var.env}-app-sql-${var.name_suffix}"
}

# Ancla para que la instancia espere a que exista la conexión de Private
# Service Access (vive en otra etapa, así que no hay dependencia directa).
resource "terraform_data" "psa" {
  input = var.psa_connection
}

resource "google_sql_database_instance" "primary" {
  project             = var.project_id
  name                = local.name
  region              = var.region
  database_version    = var.database_version
  encryption_key_name = var.kms_key
  deletion_protection = var.deletion_protection

  settings {
    # ENTERPRISE explícito: en PostgreSQL 16 o mayor el valor por defecto es
    # ENTERPRISE_PLUS, que no admite máquinas chicas y cuesta más.
    edition           = "ENTERPRISE"
    tier              = var.tier
    availability_type = var.high_availability ? "REGIONAL" : "ZONAL"
    disk_type         = "PD_SSD"
    disk_size         = var.disk_size_gb
    disk_autoresize   = true
    user_labels       = var.labels

    # Solo IP privada (regla 3) y solo conexiones cifradas con certificado de
    # cliente; el Cloud SQL Auth Proxy y los conectores lo cumplen solos.
    ip_configuration {
      ipv4_enabled    = false
      private_network = var.network_id
      ssl_mode        = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    }

    # Respaldo diario + PITR: se puede volver a cualquier minuto de los últimos
    # pitr_log_retention_days días (RPO de minutos, meta ≤ 15 min).
    # Con native_backups_enabled = false los hace Backup and DR (módulo
    # backup-dr, ADR 0023): una instancia no puede usar los dos, y el PITR lo
    # gobierna el plan de Backup and DR. Los demás campos se quedan como están.
    backup_configuration {
      enabled                        = var.native_backups_enabled
      start_time                     = "08:00" # 02:00 en Ciudad de México
      location                       = var.region
      point_in_time_recovery_enabled = var.native_backups_enabled
      transaction_log_retention_days = var.pitr_log_retention_days

      backup_retention_settings {
        retained_backups = var.backup_retention_count
        retention_unit   = "COUNT"
      }
    }

    maintenance_window {
      day          = 7 # domingo
      hour         = 9 # 03:00 en Ciudad de México
      update_track = "stable"
    }

    insights_config {
      query_insights_enabled  = true
      record_application_tags = false
      record_client_address   = false
    }

    # Banderas que pide el CIS Benchmark para PostgreSQL (sección 6.2):
    # registrar conexiones, bloqueos y errores, y activar pgaudit.
    # iam_authentication permite entrar con cuentas de servicio en lugar de
    # contraseñas. Se escriben fijas (no con dynamic) para que checkov las vea;
    # la réplica repite la misma lista.
    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }
    database_flags {
      name  = "cloudsql.enable_pgaudit"
      value = "on"
    }
    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }
    database_flags {
      name  = "log_connections"
      value = "on"
    }
    database_flags {
      name  = "log_disconnections"
      value = "on"
    }
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }
    database_flags {
      name  = "log_hostname"
      value = "on"
    }
    database_flags {
      name  = "log_duration"
      value = "on"
    }
    database_flags {
      name  = "log_statement"
      value = "ddl"
    }
    database_flags {
      name  = "log_min_messages"
      value = "warning"
    }
    database_flags {
      name  = "log_min_error_statement"
      value = "error"
    }
    database_flags {
      name  = "log_min_duration_statement"
      value = "-1"
    }
    database_flags {
      name  = "log_temp_files"
      value = "0"
    }
  }

  depends_on = [terraform_data.psa]
}

# Réplica de lectura en otra región (DR). Si us-central1 falla, el runbook de
# conmutación la promueve a principal (docs/runbooks/conmutacion-dr.md).
resource "google_sql_database_instance" "dr_replica" {
  count = var.dr_replica != null ? 1 : 0

  project              = var.project_id
  name                 = "${local.name}-dr"
  region               = var.dr_replica.region
  database_version     = var.database_version
  master_instance_name = google_sql_database_instance.primary.name
  encryption_key_name  = var.dr_replica.kms_key
  deletion_protection  = var.deletion_protection

  replica_configuration {
    failover_target = false
  }

  settings {
    edition           = "ENTERPRISE"
    tier              = coalesce(var.dr_replica.tier, var.tier)
    availability_type = "ZONAL"
    disk_type         = "PD_SSD"
    disk_autoresize   = true
    user_labels       = var.labels

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.network_id
      ssl_mode        = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    }

    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }
    database_flags {
      name  = "cloudsql.enable_pgaudit"
      value = "on"
    }
    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }
    database_flags {
      name  = "log_connections"
      value = "on"
    }
    database_flags {
      name  = "log_disconnections"
      value = "on"
    }
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }
    database_flags {
      name  = "log_hostname"
      value = "on"
    }
    database_flags {
      name  = "log_duration"
      value = "on"
    }
    database_flags {
      name  = "log_statement"
      value = "ddl"
    }
    database_flags {
      name  = "log_min_messages"
      value = "warning"
    }
    database_flags {
      name  = "log_min_error_statement"
      value = "error"
    }
    database_flags {
      name  = "log_min_duration_statement"
      value = "-1"
    }
    database_flags {
      name  = "log_temp_files"
      value = "0"
    }
  }
}

resource "google_sql_database" "this" {
  for_each = toset(var.databases)

  project  = var.project_id
  instance = google_sql_database_instance.primary.name
  name     = each.value
}

# Usuarios IAM: el usuario de base de datos es el email de la cuenta sin el
# sufijo ".gserviceaccount.com". No hay contraseña que guardar.
resource "google_sql_user" "iam" {
  for_each = var.iam_service_accounts

  project  = var.project_id
  instance = google_sql_database_instance.primary.name
  name     = trimsuffix(each.value, ".gserviceaccount.com")
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"
}
