# 6-observability (CLAUDE.md §3.6 "Detectar"): logs centralizados, alertas y
# un tablero. Security Command Center queda fuera: requiere organización.

locals {
  labels = {
    env         = "common"
    app         = "observability"
    owner       = "gcp-seguridad-admins"
    cost_center = var.cost_center
    managed_by  = "terraform"
  }

  channels = [for c in google_monitoring_notification_channel.email : c.id]
}

data "terraform_remote_state" "security" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "2-security"
  }
}

data "google_project" "this" {
  project_id = var.project_id
}

# --- Logs centralizados ---

module "logs_bucket" {
  source = "../../modules/storage"

  project_id     = var.project_id
  name           = "bnt-common-logs-${data.google_project.this.number}"
  location       = "us-central1"
  kms_key        = data.terraform_remote_state.security.outputs.kms_keys["common-usc1"]["gcs"]
  retention_days = var.log_retention_days
  labels         = local.labels

  # CIS 2.3, apagado por defecto (null = el módulo no crea política y el plan
  # no cambia). Encendido, los logs no se pueden borrar ni sobrescribir durante
  # log_retention_days y el candado es IRREVERSIBLE: ver log_retention_locked.
  retention_policy = var.log_retention_locked ? { days = var.log_retention_days, is_locked = true } : null
}

# Auditoría, firewall, flow logs de las VPC y GKE van al bucket cifrado.
resource "google_logging_project_sink" "central" {
  project                = var.project_id
  name                   = "bnt-common-central-sink"
  destination            = "storage.googleapis.com/${module.logs_bucket.name}"
  unique_writer_identity = true

  filter = join(" OR ", [
    "logName:\"cloudaudit.googleapis.com\"",
    "logName:\"compute.googleapis.com%2Ffirewall\"",
    "logName:\"compute.googleapis.com%2Fvpc_flows\"",
    "resource.type=\"k8s_cluster\"",
  ])
}

resource "google_storage_bucket_iam_member" "sink_writer" {
  bucket = module.logs_bucket.name
  role   = "roles/storage.objectCreator"
  member = google_logging_project_sink.central.writer_identity
}

# --- Alertas ---

resource "google_monitoring_notification_channel" "email" {
  count = var.notification_email == null ? 0 : 1

  project      = var.project_id
  display_name = "Equipo Banorte (correo)"
  type         = "email"
  labels       = { email_address = var.notification_email }
}

locals {
  # nombre => métrica, recurso, umbral, alineación y descripción
  alerts = {
    sql-cpu = {
      metric    = "cloudsql.googleapis.com/database/cpu/utilization"
      resource  = "cloudsql_database"
      threshold = 0.8
      aligner   = "ALIGN_MEAN"
      doc       = "CPU de Cloud SQL arriba del 80 % por 5 minutos."
    }
    sql-disco = {
      metric    = "cloudsql.googleapis.com/database/disk/utilization"
      resource  = "cloudsql_database"
      threshold = 0.85
      aligner   = "ALIGN_MEAN"
      doc       = "Disco de Cloud SQL arriba del 85 %."
    }
    sql-atraso-replica = {
      metric    = "cloudsql.googleapis.com/database/replication/replica_lag"
      resource  = "cloudsql_database"
      threshold = 60
      aligner   = "ALIGN_MAX"
      doc       = "La réplica de DR va más de 60 s atrasada: el RPO real se acerca a la meta de 15 min."
    }
    gke-reinicios = {
      metric    = "kubernetes.io/container/restart_count"
      resource  = "k8s_container"
      threshold = 5
      aligner   = "ALIGN_DELTA"
      doc       = "Algún contenedor de GKE se reinició más de 5 veces en 5 minutos."
    }
  }
}

resource "google_monitoring_alert_policy" "this" {
  for_each = local.alerts

  project               = var.project_id
  display_name          = "bnt-${each.key}"
  combiner              = "OR"
  notification_channels = local.channels
  user_labels           = local.labels

  documentation {
    content   = each.value.doc
    mime_type = "text/markdown"
  }

  conditions {
    display_name = each.value.doc
    condition_threshold {
      filter          = "metric.type=\"${each.value.metric}\" AND resource.type=\"${each.value.resource}\""
      comparison      = "COMPARISON_GT"
      threshold_value = each.value.threshold
      duration        = "300s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = each.value.aligner
      }
    }
  }
}

# --- Tablero ---

# La API reescribe el JSON del tablero (agrega etag, name, plotType, targetAxis
# y quita posiciones en 0), lo que daría un drift falso todos los días. Se
# ignora esa reescritura, pero si la definición cambia en el código el tablero
# se recrea (replace_triggered_by), así que el código sigue mandando.
resource "terraform_data" "dashboard_definition" {
  input = local.dashboard_json
}

resource "google_monitoring_dashboard" "main" {
  project        = var.project_id
  dashboard_json = local.dashboard_json

  lifecycle {
    ignore_changes       = [dashboard_json]
    replace_triggered_by = [terraform_data.dashboard_definition]
  }
}

locals {
  dashboard_json = jsonencode({
    displayName = "bnt-datacenter"
    mosaicLayout = {
      columns = 12
      tiles = [for i, k in keys(local.alerts) : {
        xPos   = (i % 2) * 6
        yPos   = floor(i / 2) * 4
        width  = 6
        height = 4
        widget = {
          title = local.alerts[k].doc
          xyChart = {
            dataSets = [{
              timeSeriesQuery = {
                timeSeriesFilter = {
                  filter      = "metric.type=\"${local.alerts[k].metric}\" AND resource.type=\"${local.alerts[k].resource}\""
                  aggregation = { alignmentPeriod = "300s", perSeriesAligner = local.alerts[k].aligner }
                }
              }
            }]
          }
        }
      }]
    }
  })
}
