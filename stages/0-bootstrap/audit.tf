# Logs de auditoría de acceso a datos de Cloud Storage (CIS 2.1): quedan
# registradas las lecturas y escrituras del estado de Terraform, incluido
# quién lo leyó. Importa porque el estado de 3-networks guarda la clave de la
# VPN (ADR 0005). Aplica a todos los buckets del proyecto.
resource "google_project_iam_audit_config" "storage" {
  project = var.project_id
  service = "storage.googleapis.com"

  audit_log_config {
    log_type = "DATA_READ"
  }

  audit_log_config {
    log_type = "DATA_WRITE"
  }
}
