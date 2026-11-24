# Perímetro de VPC Service Controls para los proyectos de producción.
# Protege las APIs de Google de los proyectos (Cloud SQL, Storage, Redis,
# Filestore, Secret Manager); no filtra el tráfico del balanceador interno.
#
# Por defecto va en dry_run: registra lo que bloquearía, sin bloquear.
# Pasar a modo forzado es una decisión aparte, después de revisar los registros.
#
# SIN CONFIRMAR contra GCP: el valor "RESTRICTED-SERVICES", los nombres de los
# servicios y el comodín "*" de las reglas de entrada están escritos de memoria
# (el proveedor simulado de las pruebas no los valida).
#
# Nota: no lleva etiquetas porque estos recursos no las admiten.

locals {
  # La política es una sola por organización: se crea o se reusa la recibida.
  access_policy_id = var.access_policy_id != null ? var.access_policy_id : google_access_context_manager_access_policy.this[0].name

  # spec (dry-run) y status (forzado) llevan exactamente el mismo contenido;
  # solo cambia en cuál de los dos bloques se escribe.
  perimeter_resources = [for n in values(var.project_numbers) : "projects/${n}"]
}

resource "google_access_context_manager_access_policy" "this" {
  count = var.access_policy_id == null ? 1 : 0

  parent = "organizations/${var.organization_id}"
  title  = "bnt-access-policy"
}

resource "google_access_context_manager_service_perimeter" "this" {
  parent = "accessPolicies/${local.access_policy_id}"
  name   = "accessPolicies/${local.access_policy_id}/servicePerimeters/${var.perimeter_name}"
  title  = var.perimeter_name

  perimeter_type = "PERIMETER_TYPE_REGULAR"

  # true: la configuración de prueba vive en spec y status queda vacío.
  use_explicit_dry_run_spec = var.dry_run

  # Modo auditoría (por defecto).
  dynamic "spec" {
    for_each = var.dry_run ? [1] : []

    content {
      resources           = local.perimeter_resources
      restricted_services = var.restricted_services

      vpc_accessible_services {
        enable_restriction = true
        allowed_services   = ["RESTRICTED-SERVICES"]
      }

      dynamic "ingress_policies" {
        for_each = var.ingress_identities

        content {
          title = ingress_policies.key

          ingress_from {
            identities = [ingress_policies.value]

            sources {
              access_level = "*"
            }
          }

          ingress_to {
            resources = ["*"]

            operations {
              service_name = "*"
            }
          }
        }
      }
    }
  }

  # Modo forzado.
  dynamic "status" {
    for_each = var.dry_run ? [] : [1]

    content {
      resources           = local.perimeter_resources
      restricted_services = var.restricted_services

      vpc_accessible_services {
        enable_restriction = true
        allowed_services   = ["RESTRICTED-SERVICES"]
      }

      dynamic "ingress_policies" {
        for_each = var.ingress_identities

        content {
          title = ingress_policies.key

          ingress_from {
            identities = [ingress_policies.value]

            sources {
              access_level = "*"
            }
          }

          ingress_to {
            resources = ["*"]

            operations {
              service_name = "*"
            }
          }
        }
      }
    }
  }
}
