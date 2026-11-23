# Memorystore para Redis (paso 5 del Diagrama 3): solo IP privada por Private
# Service Access, cifrado en reposo con llave propia, TLS en tránsito y AUTH.
# Con high_availability la instancia es STANDARD_HA (réplica en otra zona y
# failover automático). No hay réplica entre regiones: se trata como caché.
#
# DEPENDENCIAS EXTERNAS (este módulo no las crea, viven en 2-security):
#   - Falta la llave KMS "redis" por entorno (hoy solo hay sql, gcs, gke y secrets).
#   - Falta el permiso roles/cloudkms.cryptoKeyEncrypterDecrypter sobre esa llave
#     para el agente de servicio de Memorystore
#     (service-<número de proyecto>@cloud-redis.iam.gserviceaccount.com).
#   Sin ambas cosas el primer apply falla.
#
# TODO: hace falta un ADR. Con auth_enabled = true, Google genera la contraseña
# (auth_string) y queda en el estado de Terraform, contra la sección 5 de
# CLAUDE.md ("nada de secretos en el estado"). Se acepta, igual que la clave de
# la HA VPN (ADR 0005). Por eso el módulo NO la expone como salida.

locals {
  name = var.name_suffix == "" ? "bnt-${var.env}-app-redis" : "bnt-${var.env}-app-redis-${var.name_suffix}"
}

# Ancla para que la instancia espere a que exista la conexión de Private
# Service Access (vive en otra etapa, así que no hay dependencia directa).
resource "terraform_data" "psa" {
  input = var.psa_connection
}

resource "google_redis_instance" "this" {
  project        = var.project_id
  name           = local.name
  region         = var.region
  redis_version  = var.redis_version
  tier           = var.high_availability ? "STANDARD_HA" : "BASIC"
  memory_size_gb = var.memory_size_gb
  labels         = var.labels

  # Solo IP privada (regla 3): la instancia recibe una IP del rango de PSA.
  connect_mode       = "PRIVATE_SERVICE_ACCESS"
  authorized_network = var.network_id

  # Cifrado en reposo con llave propia (regla 4) y en tránsito con TLS.
  customer_managed_key    = var.kms_key
  transit_encryption_mode = "SERVER_AUTHENTICATION"
  auth_enabled            = var.auth_enabled

  maintenance_policy {
    weekly_maintenance_window {
      day = var.maintenance_window.day
      start_time {
        hours   = var.maintenance_window.hour
        minutes = 0
        seconds = 0
        nanos   = 0
      }
    }
  }

  depends_on = [terraform_data.psa]
}
