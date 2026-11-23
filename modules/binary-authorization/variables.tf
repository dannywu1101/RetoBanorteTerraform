variable "project_id" {
  description = "Proyecto cuya política de Binary Authorization se administra (hay una sola por proyecto)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "keyring_id" {
  description = "ID del keyring donde se crea la llave de firma (salida kms_keyrings[...] de 2-security)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/(us-central1|us-east4)/keyRings/[^/]+$", var.keyring_id))
    error_message = "keyring_id debe ser el ID completo de un keyring en us-central1 o us-east4."
  }
}

variable "signing_key_name" {
  description = "Nombre de la llave de firma. Las llaves de KMS no se pueden borrar ni renombrar."
  type        = string
  default     = "image-signing"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,62}$", var.signing_key_name))
    error_message = "signing_key_name debe usar minúsculas, dígitos y guiones."
  }
}

variable "signing_key_versions" {
  description = "Versiones de la llave de firma que el attestor acepta. Normalmente una; durante una rotación, la vieja y la nueva (docs/runbooks/rotar-llave-firma.md)."
  type        = list(number)
  default     = [1]

  validation {
    condition     = length(var.signing_key_versions) > 0 && alltrue([for v in var.signing_key_versions : v >= 1 && floor(v) == v])
    error_message = "signing_key_versions debe tener al menos una versión y todas deben ser enteros desde 1."
  }

  validation {
    condition     = length(distinct(var.signing_key_versions)) == length(var.signing_key_versions)
    error_message = "signing_key_versions no puede repetir versiones."
  }
}

variable "attestor_name" {
  description = "Nombre del attestor que verifica las firmas."
  type        = string
  default     = "bnt-common-build-attestor"

  validation {
    condition     = can(regex("^bnt-[a-z0-9-]+-attestor$", var.attestor_name))
    error_message = "attestor_name debe empezar con 'bnt-' y terminar en '-attestor'."
  }
}

variable "cluster_rules" {
  description = "Excepciones a la regla por defecto (bloquear): \"<región>.<clúster>\" => ENFORCE (bloquea las imágenes sin firma) o DRYRUN (las deja pasar y lo registra en auditoría)."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for c in keys(var.cluster_rules) : can(regex("^(us-central1|us-east4)\\.[a-z][a-z0-9-]{0,39}$", c))])
    error_message = "Cada clave debe ser \"<región>.<clúster>\" con región us-central1 o us-east4."
  }

  validation {
    condition     = alltrue([for m in values(var.cluster_rules) : contains(["ENFORCE", "DRYRUN"], m)])
    error_message = "El modo debe ser ENFORCE o DRYRUN."
  }
}

# TODO(equipo): cuenta del pipeline que construya las imágenes. Hoy no existe
# (el desarrollo de aplicaciones está fuera de alcance), por eso va vacío.
variable "signers" {
  description = "Quién puede firmar imágenes: alias => miembro IAM. El alias es fijo para que el plan funcione aunque el email aún no se conozca."
  type        = map(string)
  default     = {}

  # Permisos solo a cuentas de servicio o grupos, nunca a personas (CLAUDE.md §3.2).
  validation {
    condition     = alltrue([for m in values(var.signers) : can(regex("^(serviceAccount|group):[^@\\s]+@[^@\\s]+$", m))])
    error_message = "Los firmantes deben ser serviceAccount:<email> o group:<email>; nunca user:."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte (se aplican a la llave; la nota, el attestor y la política no admiten etiquetas)."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir env, app, owner, cost_center y managed_by."
  }

  validation {
    condition     = lookup(var.labels, "managed_by", "") == "terraform"
    error_message = "labels.managed_by debe ser 'terraform'."
  }
}
