# Alerta cada vez que una persona usa el proyecto con permisos de
# administración (ADR 0025). Sin organización no hay grupos, así que el rol
# `owner` de una persona queda como excepción documentada; esta alerta es su
# control compensatorio. NO toca el IAM de esa persona.
#
# Alerta basada en logs (condition_matched_log), no métrica de logs + umbral:
# Google la recomienda para eventos "raros e importantes" en los que importa
# que algo pasó, no una tendencia, y no crea una métrica de usuario (que se
# cobra como métrica personalizada).
#   https://docs.cloud.google.com/logging/docs/alerting/monitoring-logs
#   https://docs.cloud.google.com/logging/docs/alerting/log-based-alerts
#
# Qué vigila: los logs de auditoría de actividad de administración (cambios de
# configuración o metadatos; las lecturas van a Data Access y NO entran) hechos
# por un principal con correo que no sea cuenta de servicio. El "@" deja fuera
# a los principales internos de GKE (system:serviceaccount:..., system:gke-...).
#
# FILTRO SIN CONFIRMAR CONTRA GCP con eventos reales: las pruebas usan un
# proveedor simulado.

# El principal no va en el código. null o "" = cualquier persona; el pipeline
# hoy no pasa esta variable (no hay TF_VAR_owner_principal_email en los
# workflows), así que en el sandbox vale para cualquier persona.
variable "owner_principal_email" {
  description = "Correo de la persona con rol owner (excepción del ADR 0025). null o \"\" = la alerta vigila a cualquier usuario que no sea cuenta de servicio."
  type        = string
  default     = null
  sensitive   = true

  validation {
    condition = (
      var.owner_principal_email == null ? true :
      var.owner_principal_email == "" ? true :
      can(regex("^[^@\\s\"]+@[^@\\s\"]+\\.[a-z]{2,}$", var.owner_principal_email)) &&
      !endswith(lower(var.owner_principal_email), "gserviceaccount.com")
    )
    error_message = "owner_principal_email debe ser vacío o el correo de una persona (no de una cuenta de servicio)."
  }
}

locals {
  owner_principal = var.owner_principal_email == null ? "" : var.owner_principal_email

  owner_usage_filter = join("\n", compact([
    "log_id(\"cloudaudit.googleapis.com/activity\")",
    "AND protoPayload.authenticationInfo.principalEmail:\"@\"",
    "AND NOT protoPayload.authenticationInfo.principalEmail:\"gserviceaccount.com\"",
    local.owner_principal == "" ? "" : "AND protoPayload.authenticationInfo.principalEmail=\"${local.owner_principal}\"",
  ]))
}

resource "google_monitoring_alert_policy" "owner_usage" {
  project               = var.project_id
  display_name          = "bnt-audit-uso-owner"
  combiner              = "OR"
  notification_channels = local.channels
  user_labels           = local.labels
  severity              = "WARNING"

  documentation {
    content   = "ADR 0025. Una persona (no una cuenta de servicio) hizo una acción de administración en el proyecto: $${log.extracted_label.principal}. Revisar en los logs de auditoría de actividad qué hizo y si estaba previsto (los cambios normales van por el pipeline, con cuentas de servicio)."
    mime_type = "text/markdown"
  }

  conditions {
    display_name = "Acción de administración hecha por una persona"
    condition_matched_log {
      filter = local.owner_usage_filter

      # Solo el principal: cada valor extraído abre su propia línea de alertas,
      # y la API limita a 2 alertas nuevas por minuto y 20 por día por política.
      # No se extrae timestamp (deja a la alerta sin notificar).
      label_extractors = {
        principal = "EXTRACT(protoPayload.authenticationInfo.principalEmail)"
      }
    }
  }

  # Obligatorio en alertas con LogMatch; 5 min y 30 min son los mínimos.
  alert_strategy {
    notification_rate_limit {
      period = "300s"
    }
    auto_close = "1800s"
  }
}
