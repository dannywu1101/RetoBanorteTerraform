# 0-bootstrap: lo mínimo para que el resto de las etapas se pueda aplicar
# desde un pipeline, sin llaves JSON y sin estado en la computadora de nadie.
#
#   apis.tf   APIs del proyecto, declaradas como código
#   state.tf  llave KMS + bucket de estado cifrado
#   iam.tf    cuentas de servicio del pipeline (plan y apply)
#   wif.tf    Workload Identity Federation para GitHub Actions
#   audit.tf  logs de auditoría de acceso a datos de Cloud Storage
#
# OJO: esta etapa es PERMANENTE (ADR 0006). La llave KMS no se puede borrar y
# un pool de WIF borrado bloquea su nombre 30 días. No se destruye tras demos.

data "google_project" "this" {
  project_id = var.project_id
}

locals {
  labels = {
    env         = "common"
    app         = var.app
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "terraform"
  }

  state_bucket_name = coalesce(var.state_bucket_name, "bnt-common-tfstate-${data.google_project.this.number}")
}
