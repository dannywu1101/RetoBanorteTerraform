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
# Nombres cotejados el 2 dic 2026 con la lista oficial; los 7 existen y son
# constraints heredadas:
#   https://docs.cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints
#
# SIN MODO DE PRUEBA: GCP no acepta dry_run_spec con constraints heredadas
# (https://docs.cloud.google.com/resource-manager/docs/organization-policy/dry-run-policy).
# El camino seguro para una organización nueva es otro (ADR 0028):
#   - org_policies_enabled = false  -> no se crea ninguna política.
#   - org_policies_excluded         -> deja fuera las que se indiquen (alcance mínimo).
#   - existing_org_policies         -> importa las que la organización ya trae
#     (secure by default) en vez de chocar con un 409 al crearlas.
locals {
  policy_boolean_constraints = [
    "iam.disableServiceAccountKeyCreation",
    "compute.skipDefaultNetworkCreation",
    "sql.restrictPublicIp",
    "storage.publicAccessPrevention",
    "iam.disableServiceAccountKeyUpload",
  ]
  policy_deny_all_constraints = ["compute.vmExternalIpAccess"]
  policy_allowed_locations    = ["us-central1", "us-east4"]

  # Lo que de verdad se crea, después del interruptor y de las exclusiones.
  enabled_boolean_constraints  = var.org_policies_enabled ? setsubtract(local.policy_boolean_constraints, var.org_policies_excluded) : []
  enabled_deny_all_constraints = var.org_policies_enabled ? setsubtract(local.policy_deny_all_constraints, var.org_policies_excluded) : []
  enabled_locations_constraint = var.org_policies_enabled && !contains(var.org_policies_excluded, "gcp.resourceLocations")
  enabled_allowed_locations    = local.enabled_locations_constraint ? local.policy_allowed_locations : []

  # Políticas que ya existen en la organización y que esta raíz administra:
  # se importan al estado en lugar de crearse.
  import_boolean   = setintersection(var.existing_org_policies, local.enabled_boolean_constraints)
  import_deny_all  = setintersection(var.existing_org_policies, local.enabled_deny_all_constraints)
  import_locations = local.enabled_locations_constraint ? setintersection(var.existing_org_policies, ["gcp.resourceLocations"]) : []
}

module "org_policies" {
  source = "../../modules/org-policies"

  parent = "organizations/${var.org_id}"

  boolean_constraints  = local.enabled_boolean_constraints
  deny_all_constraints = local.enabled_deny_all_constraints
  allowed_locations    = local.enabled_allowed_locations
}

# Una organización creada después de mayo de 2024 ya trae políticas forzadas
# (secure by default), entre ellas iam.disableServiceAccountKeyUpload:
#   https://docs.cloud.google.com/resource-manager/docs/secure-by-default-organizations
# Crear otra vez una política que ya existe devuelve 409. Antes del apply, lista
# las existentes (gcloud org-policies list --organization=<org_id>) y pon en
# existing_org_policies las que coincidan con las de arriba.
import {
  for_each = local.import_boolean

  to = module.org_policies.google_org_policy_policy.boolean[each.key]
  id = "organizations/${var.org_id}/policies/${each.key}"
}

import {
  for_each = local.import_deny_all

  to = module.org_policies.google_org_policy_policy.deny_all[each.key]
  id = "organizations/${var.org_id}/policies/${each.key}"
}

import {
  for_each = local.import_locations

  to = module.org_policies.google_org_policy_policy.locations[0]
  id = "organizations/${var.org_id}/policies/${each.key}"
}
