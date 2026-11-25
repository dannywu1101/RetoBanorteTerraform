# OS Login a nivel de proyecto (CIS GCP 4.4).
#
# Con este metadato, toda VM del proyecto que no diga lo contrario usa OS Login:
# el acceso por SSH se decide con permisos de IAM (roles/compute.osLogin y
# roles/compute.osAdminLogin) y queda en los logs de auditoría, en vez de
# depender de llaves SSH guardadas en metadatos.
#
# El servidor LLM (modules/llm-server) ya lo ponía en su instancia. Esto lo
# vuelve el valor por defecto del proyecto, para que una VM nueva no dependa de
# que su módulo se acuerde de ponerlo.
#
# Va en 2-security porque es un control de seguridad de todo el proyecto y no
# de un entorno. Con organización, lo propio es la política
# compute.requireOsLogin en 1-org (que no existe todavía).
resource "google_compute_project_metadata_item" "os_login" {
  project = var.project_id
  key     = "enable-oslogin"
  value   = "TRUE"
}
