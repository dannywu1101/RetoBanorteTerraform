variable "project_id" {
  description = "Proyecto del clúster (y de su fleet)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "env" {
  description = "Entorno: dev, qa o prod."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.env)
    error_message = "env debe ser dev, qa o prod."
  }
}

variable "cluster_id" {
  description = "ID del clúster (salida cluster_id del módulo gke): projects/<p>/locations/<r>/clusters/<nombre>."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/(us-central1|us-east4)/clusters/[a-z][a-z0-9-]{0,39}$", var.cluster_id))
    error_message = "cluster_id debe ser el ID completo de un clúster en us-central1 o us-east4."
  }
}

variable "workload_identity_pool" {
  description = "Pool de Workload Identity del clúster (salida workload_identity_pool del módulo gke)."
  type        = string
}

variable "package" {
  description = "Ruta del paquete de manifiestos en Artifact Registry, sin etiqueta ni digest: <región>-docker.pkg.dev/<proyecto>/<repositorio>/<paquete>."
  type        = string

  validation {
    condition     = can(regex("^(us-central1|us-east4)-docker\\.pkg\\.dev/[a-z0-9-]+/[a-z0-9-]+/[a-z0-9._/-]+$", var.package))
    error_message = "package debe ser una ruta de Artifact Registry en us-central1 o us-east4, sin etiqueta (:) ni digest (@)."
  }
}

variable "package_digest" {
  description = "Digest del paquete aprobado (sha256:...). Cambiarlo por pull request es promover a este entorno."
  type        = string

  validation {
    condition     = can(regex("^sha256:[a-f0-9]{64}$", var.package_digest))
    error_message = "package_digest debe ser sha256: seguido de 64 caracteres hexadecimales."
  }
}

variable "repository_name" {
  description = "Repositorio de Artifact Registry donde vive el paquete; la cuenta de Config Sync recibe lectura sobre él."
  type        = string
}

variable "repository_location" {
  description = "Región del repositorio de paquetes."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.repository_location)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "create_feature" {
  description = "Crea la función Config Sync de la fleet. Es una sola por proyecto: si otra raíz del mismo proyecto ya la creó, va en false."
  type        = bool
  default     = true
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte."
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
