# Políticas de organización en la raíz: las heredan todas las carpetas y
# proyectos (CLAUDE.md §3.3 y reglas 1, 2, 3 y 5 de la sección 6).
#
# Son 7: las 4 del diseño (sin IP pública en VMs, sin llaves de cuentas de
# servicio, solo dos regiones, sin red default) y las 3 de la decisión 5
# (Cloud SQL sin IP pública, buckets sin acceso público, sin subir llaves de
# cuentas de servicio). El módulo no trae esas 3 por defecto: las pasa esta raíz.
#
# "En prod, dos aprobaciones" NO es una política de organización: es un control
# del pipeline (ADR 0007).
#
# SIN CONFIRMAR CONTRA GCP: los nombres de los constraints salen de memoria.
module "org_policies" {
  source = "../../modules/org-policies"

  parent = "organizations/${var.org_id}"

  boolean_constraints = [
    "iam.disableServiceAccountKeyCreation",
    "compute.skipDefaultNetworkCreation",
    "sql.restrictPublicIp",
    "storage.publicAccessPrevention",
    "iam.disableServiceAccountKeyUpload",
  ]

  deny_all_constraints = ["compute.vmExternalIpAccess"]
  allowed_locations    = ["us-central1", "us-east4"]
}
