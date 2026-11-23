# Cuentas de servicio por defecto del proyecto (hoy solo existe la de Compute
# Engine, <número>-compute@developer). Google la crea sola al habilitar la API
# y cualquier VM o servicio que no indique cuenta la usaría.
#
# Nada del proyecto la usa: cada carga tiene su propia cuenta sin llaves
# (nodos de GKE, servidor LLM, Cloud Run). Se deshabilita para que no pueda
# usarse por descuido (CIS GCP 4.1) y para que deje de contar como recurso sin
# administrar en el inventario (docs/runbooks/inventario-activos-2026-11-23.md).
#
# DISABLE no la borra. Con REVERT, quitar este recurso la vuelve a habilitar.
resource "google_project_default_service_accounts" "this" {
  project        = var.project_id
  action         = "DISABLE"
  restore_policy = "REVERT"
}
