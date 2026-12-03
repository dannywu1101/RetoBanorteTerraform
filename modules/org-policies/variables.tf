variable "parent" {
  description = "Dónde se aplican las políticas: organizations/<n>, folders/<n> o projects/<id>."
  type        = string

  validation {
    condition     = can(regex("^(organizations/[0-9]+|folders/[0-9]+|projects/[a-z][a-z0-9-]{4,28}[a-z0-9])$", var.parent))
    error_message = "parent debe ser organizations/<número>, folders/<número> o projects/<id>."
  }
}

variable "boolean_constraints" {
  description = "Constraints booleanas que se fuerzan (enforce = TRUE), sin el prefijo constraints/. Las políticas extra de la decisión 5 las pasa la raíz 1-org."
  type        = set(string)
  default = [
    "iam.disableServiceAccountKeyCreation",
    "compute.skipDefaultNetworkCreation",
  ]

  validation {
    condition     = alltrue([for c in var.boolean_constraints : can(regex("^[a-zA-Z]+\\.[a-zA-Z0-9.]+$", c))])
    error_message = "Cada constraint debe escribirse sin el prefijo 'constraints/' y con la forma servicio.nombre, p. ej. iam.disableServiceAccountKeyCreation."
  }
}

variable "deny_all_constraints" {
  description = "Constraints de lista a las que se les niega todo valor (deny_all = TRUE), sin el prefijo constraints/."
  type        = set(string)
  default     = ["compute.vmExternalIpAccess"]

  validation {
    condition     = alltrue([for c in var.deny_all_constraints : can(regex("^[a-zA-Z]+\\.[a-zA-Z0-9.]+$", c))])
    error_message = "Cada constraint debe escribirse sin el prefijo 'constraints/' y con la forma servicio.nombre, p. ej. compute.vmExternalIpAccess."
  }
}

variable "allowed_locations" {
  description = "Regiones permitidas para crear recursos (gcp.resourceLocations). Lista vacía = no se crea la política."
  type        = list(string)
  default     = ["us-central1", "us-east4"]

  validation {
    condition     = alltrue([for r in var.allowed_locations : contains(["us-central1", "us-east4"], r)])
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

# GCP solo acepta dry_run_spec con constraints personalizadas, administradas
# (*.managed.*) y cuatro heredadas (gcp.restrictServiceUsage,
# gcp.restrictEndpointUsage, gcp.restrictTLSVersion y
# gcp.restrictTLSCipherSuites); con cualquier otra la API devuelve error:
#   https://docs.cloud.google.com/resource-manager/docs/organization-policy/dry-run-policy
# Las constraints por defecto de este módulo son heredadas, así que con ellas
# dry_run = true fallaría al aplicar. La validación lo detiene en el plan.
variable "dry_run" {
  description = "true = las políticas solo se auditan (dry_run_spec) y no se aplican. Solo vale con constraints administradas (*.managed.*) o las cuatro heredadas que admiten modo de prueba, y sin allowed_locations."
  type        = bool
  default     = false

  validation {
    condition = !var.dry_run || (
      length(var.allowed_locations) == 0 &&
      alltrue([
        for c in setunion(var.boolean_constraints, var.deny_all_constraints) :
        strcontains(c, ".managed.") || contains(["gcp.restrictServiceUsage", "gcp.restrictEndpointUsage", "gcp.restrictTLSVersion", "gcp.restrictTLSCipherSuites"], c)
      ])
    )
    error_message = "dry_run = true solo se admite con constraints administradas (*.managed.*) o gcp.restrictServiceUsage, gcp.restrictEndpointUsage, gcp.restrictTLSVersion y gcp.restrictTLSCipherSuites, y con allowed_locations vacío (gcp.resourceLocations no admite modo de prueba). Con constraints heredadas la API de GCP rechaza dry_run_spec."
  }
}
