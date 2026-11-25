# Memorystore para Redis (paso 5 del Diagrama 3): solo IP privada por Private
# Service Access, cifrado en reposo con llave propia, TLS en tránsito y AUTH.
# Con high_availability la instancia es STANDARD_HA (réplica en otra zona y
# failover automático). No hay réplica entre regiones: se trata como caché.
#
# DEPENDENCIAS EXTERNAS (este módulo no las crea, viven en 2-security):
#   - La llave KMS "redis" de cada entorno.
#   - El permiso roles/cloudkms.cryptoKeyEncrypterDecrypter sobre esa llave
#     para el agente de servicio de Memorystore
#     (service-<número de proyecto>@cloud-redis.iam.gserviceaccount.com).
#   Sin ambas cosas el apply falla.
#
# ADR 0017: con auth_enabled = true, Google genera la contraseña (auth_string)
# y queda en el estado de Terraform, contra la sección 5 de CLAUDE.md ("nada de
# secretos en el estado"). Se acepta, igual que la clave de la HA VPN (ADR
# 0005). Por eso el módulo NO la expone como salida; con auth_secret_kms_key la
# copia a Secret Manager (abajo) para que la aplicación la lea.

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

# --- Contraseña para la aplicación (ADR 0017, sección "Contraseña para la
# aplicación") ---
#
# Con auth_secret_kms_key, el módulo copia auth_string a un secreto de Secret
# Manager para que la aplicación la lea con su propia identidad (Workload
# Identity), sin pasar por las salidas de Terraform.
#
# La versión usa secret_data_wo (argumento de solo escritura, Terraform >=
# 1.11): el valor NO se guarda en el estado de la versión y, al refrescar, el
# proveedor no lo vuelve a leer (no hace falta secretmanager.versions.access
# para planear). La contraseña sigue en el estado por la instancia (ADR 0017).
#
# DEPENDENCIA EXTERNA: el agente de Secret Manager necesita permiso sobre la
# llave (2-security lo da sobre la llave "secrets" de cada keyring).

locals {
  auth_secret_enabled = var.auth_enabled && var.auth_secret_kms_key != null
}

resource "google_secret_manager_secret" "auth" {
  count = local.auth_secret_enabled ? 1 : 0

  project   = var.project_id
  secret_id = "${local.name}-auth"
  labels    = var.labels

  # Una sola réplica, en la región de la instancia, con llave propia.
  replication {
    user_managed {
      replicas {
        location = var.region
        customer_managed_encryption {
          kms_key_name = var.auth_secret_kms_key
        }
      }
    }
  }
}

resource "google_secret_manager_secret_version" "auth" {
  count = local.auth_secret_enabled ? 1 : 0

  secret                 = google_secret_manager_secret.auth[0].id
  secret_data_wo         = google_redis_instance.this.auth_string
  secret_data_wo_version = 1

  # Un argumento de solo escritura no genera diferencias: si la instancia se
  # recrea (contraseña nueva), la versión se reemplaza para copiar la nueva.
  lifecycle {
    replace_triggered_by = [google_redis_instance.this.auth_string]
  }
}

# Solo lectura del valor, solo sobre este secreto.
resource "google_secret_manager_secret_iam_member" "auth_accessor" {
  for_each = local.auth_secret_enabled ? var.auth_secret_accessors : {}

  project   = var.project_id
  secret_id = google_secret_manager_secret.auth[0].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = each.value
}
