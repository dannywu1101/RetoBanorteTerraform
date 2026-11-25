# Logs de auditoría para todos los servicios y todos los usuarios del proyecto
# (CIS 2.1): lecturas de configuración (ADMIN_READ) y lecturas y escrituras de
# datos (DATA_READ, DATA_WRITE). Sin miembros exentos: no se declara
# exempted_members en ningún tipo de log.
#
# Incluye a Cloud Storage, así que siguen registradas las lecturas y escrituras
# del estado de Terraform y quién las hizo. Importa porque el estado de
# 3-networks guarda la clave de la VPN (ADR 0005). Antes solo se auditaba
# storage.googleapis.com; esa configuración quedó cubierta por esta.
#
# Estos logs se cobran por volumen ingerido: var.audit_log_types permite
# quitar un tipo si el volumen resulta alto, a costa de incumplir el control.
resource "google_project_iam_audit_config" "all_services" {
  project = var.project_id
  service = "allServices"

  dynamic "audit_log_config" {
    for_each = var.audit_log_types

    content {
      log_type = audit_log_config.value
    }
  }
}
