# Políticas de organización (API v2) para organización, carpeta o proyecto.
# Cubren las prohibiciones de la sección 3.3 de CLAUDE.md y la regla 5
# (solo us-central1 y us-east4).
#
# Nombres de constraints cotejados el 2 dic 2026 con la lista oficial (todos
# existen y son heredados: booleanos salvo compute.vmExternalIpAccess y
# gcp.resourceLocations, que son de lista):
#   https://docs.cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints
# mock_provider no los valida: que GCP acepte cada política solo se ve al aplicar.
#
# Las políticas no admiten etiquetas, por eso el módulo no tiene `labels`.

locals {
  # Con dry_run las reglas van en dry_run_spec (solo auditoría); si no, en spec.
  # Cada lista tiene 0 o 1 elemento para usarla en un bloque dinámico.
  use_spec    = var.dry_run ? [] : [1]
  use_dry_run = var.dry_run ? [1] : []

  location_values = [for r in var.allowed_locations : "in:${r}-locations"]
}

resource "google_org_policy_policy" "boolean" {
  for_each = var.boolean_constraints

  name   = "${var.parent}/policies/${each.key}"
  parent = var.parent

  dynamic "spec" {
    for_each = local.use_spec
    content {
      rules {
        enforce = "TRUE"
      }
    }
  }

  dynamic "dry_run_spec" {
    for_each = local.use_dry_run
    content {
      rules {
        enforce = "TRUE"
      }
    }
  }
}

resource "google_org_policy_policy" "deny_all" {
  for_each = var.deny_all_constraints

  name   = "${var.parent}/policies/${each.key}"
  parent = var.parent

  dynamic "spec" {
    for_each = local.use_spec
    content {
      rules {
        deny_all = "TRUE"
      }
    }
  }

  dynamic "dry_run_spec" {
    for_each = local.use_dry_run
    content {
      rules {
        deny_all = "TRUE"
      }
    }
  }
}

# Condicional: solo existe si se pidió al menos una región.
resource "google_org_policy_policy" "locations" {
  count = length(var.allowed_locations) > 0 ? 1 : 0

  name   = "${var.parent}/policies/gcp.resourceLocations"
  parent = var.parent

  dynamic "spec" {
    for_each = local.use_spec
    content {
      rules {
        values {
          allowed_values = local.location_values
        }
      }
    }
  }

  dynamic "dry_run_spec" {
    for_each = local.use_dry_run
    content {
      rules {
        values {
          allowed_values = local.location_values
        }
      }
    }
  }
}
