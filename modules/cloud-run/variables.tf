variable "project_id" {
  description = "Proyecto donde vive el servicio (en sandbox, el mismo de la red)."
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

variable "name" {
  description = "Nombre corto del servicio. El servicio y su cuenta se llaman bnt-<entorno>-run-<nombre>."
  type        = string

  validation {
    # 17 caracteres como máximo: "bnt-prod-run-" (13) + nombre <= 30, el límite del account_id.
    condition     = can(regex("^[a-z][a-z0-9-]{0,15}[a-z0-9]$", var.name))
    error_message = "name debe tener de 2 a 17 caracteres en minúsculas, dígitos y guiones, empezar con letra y no terminar en guion."
  }
}

variable "region" {
  description = "Región del servicio. La llave KMS debe estar en la misma región."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "image" {
  description = "Imagen de Artifact Registry por digest: <región>-docker.pkg.dev/<proyecto>/<repositorio>/<imagen>@sha256:<digest>. Solo valida la forma, no que exista ni que esté firmada."
  type        = string

  validation {
    condition     = can(regex("^(us-central1|us-east4)-docker\\.pkg\\.dev/[^/@:]+/[^/@:]+/[^@:]+@sha256:[0-9a-f]{64}$", var.image))
    error_message = "image debe ser una imagen de Artifact Registry (us-central1 o us-east4) por digest sha256, sin etiqueta."
  }
}

variable "kms_key" {
  description = "Llave KMS que cifra la imagen del servicio (llave 'run' del keyring del entorno en 2-security)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "kms_key debe ser el ID completo de una llave de Cloud KMS."
  }
}

# Cloud Run no acepta self-links (https://www.googleapis.com/...): responde 400
# al crear el servicio. Por eso se valida la forma corta.
variable "network_id" {
  description = "ID de la VPC del entorno, con la forma projects/<proyecto>/global/networks/<red> (salida network_id de 3-networks). No un self-link."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/global/networks/[^/]+$", var.network_id))
    error_message = "network_id debe tener la forma projects/<proyecto>/global/networks/<red>; Cloud Run rechaza los self-link."
  }
}

variable "subnet_id" {
  description = "ID de la subred donde Direct VPC egress crea la interfaz, con la forma projects/<proyecto>/regions/<región>/subnetworks/<subred> (salida subnets[...].id de 3-networks). No un self-link."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/regions/[^/]+/subnetworks/[^/]+$", var.subnet_id))
    error_message = "subnet_id debe tener la forma projects/<proyecto>/regions/<región>/subnetworks/<subred>; Cloud Run rechaza los self-link."
  }
}

variable "ingress" {
  description = "Quién puede llegar al servicio: INGRESS_TRAFFIC_INTERNAL_ONLY (la red del proyecto y un balanceador interno de aplicación) o INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER (además, internet a través de un balanceador externo de aplicación)."
  type        = string
  default     = "INGRESS_TRAFFIC_INTERNAL_ONLY"

  validation {
    condition     = contains(["INGRESS_TRAFFIC_INTERNAL_ONLY", "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"], var.ingress)
    error_message = "ingress solo puede ser INGRESS_TRAFFIC_INTERNAL_ONLY o INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER; el acceso público (INGRESS_TRAFFIC_ALL) no se permite."
  }
}

variable "egress" {
  description = "Tráfico de salida que pasa por la red del entorno: ALL_TRAFFIC (todo, sale por el Cloud NAT del spoke) o PRIVATE_RANGES_ONLY."
  type        = string
  default     = "ALL_TRAFFIC"

  validation {
    condition     = contains(["ALL_TRAFFIC", "PRIVATE_RANGES_ONLY"], var.egress)
    error_message = "egress debe ser ALL_TRAFFIC o PRIVATE_RANGES_ONLY."
  }
}

variable "invoker_members" {
  description = "Quién puede invocar el servicio: cuentas de servicio (serviceAccount:...) o grupos (group:...). Vacío = nadie puede llamarlo. Nunca allUsers, allAuthenticatedUsers ni personas."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for m in var.invoker_members : can(regex("^(serviceAccount|group):[^@[:space:]]+@[^@[:space:]]+$", m))])
    error_message = "Cada invocador debe ser serviceAccount:<correo> o group:<correo>; allUsers, allAuthenticatedUsers y user: no se permiten."
  }
}

variable "container_port" {
  description = "Puerto en el que escucha el contenedor."
  type        = number
  default     = 8080

  validation {
    condition     = var.container_port >= 1 && var.container_port <= 65535
    error_message = "container_port debe estar entre 1 y 65535."
  }
}

variable "cpu" {
  description = "Límite de CPU del contenedor (p. ej. 1 o 0.5)."
  type        = string
  default     = "1"

  validation {
    condition     = can(regex("^([0-9]+|0\\.[0-9]+|[0-9]+m)$", var.cpu))
    error_message = "cpu debe ser un número (1, 0.5) o milicores (500m)."
  }
}

variable "memory" {
  description = "Límite de memoria del contenedor (p. ej. 512Mi o 1Gi)."
  type        = string
  default     = "512Mi"

  validation {
    condition     = can(regex("^[0-9]+(Mi|Gi)$", var.memory))
    error_message = "memory debe tener la forma 512Mi o 1Gi."
  }
}

variable "min_instances" {
  description = "Instancias mínimas siempre encendidas. 0 = escala a cero (no cuesta sin tráfico)."
  type        = number
  default     = 0

  validation {
    condition     = var.min_instances >= 0
    error_message = "min_instances no puede ser negativo."
  }
}

variable "max_instances" {
  description = "Instancias máximas."
  type        = number
  default     = 2

  validation {
    condition     = var.max_instances >= 1 && var.max_instances >= var.min_instances
    error_message = "max_instances debe ser al menos 1 y no menor que min_instances."
  }
}

variable "service_account_roles" {
  description = "Roles del proyecto para la cuenta del servicio. Por defecto solo escribir logs y métricas y leer imágenes."
  type        = set(string)
  default = [
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/artifactregistry.reader",
  ]

  validation {
    condition     = alltrue([for r in var.service_account_roles : startswith(r, "roles/") && !contains(["roles/owner", "roles/editor", "roles/viewer"], r)])
    error_message = "Los roles deben empezar con 'roles/' y no pueden ser owner, editor ni viewer."
  }
}

variable "deletion_protection" {
  description = "Impide borrar el servicio con terraform destroy. true por defecto; false en dev para poder apagar el sandbox."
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

# CIS 1.6 y 1.8: la cuenta que corre terraform apply recibe Service Account
# User solo sobre la cuenta que crea este módulo, no sobre todo el proyecto.
variable "apply_service_account" {
  description = "Correo de la cuenta que ejecuta terraform apply (salida apply_service_account de 0-bootstrap). Recibe roles/iam.serviceAccountUser solo sobre la cuenta del servicio que crea este módulo."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]@[a-z][a-z0-9-]{4,28}[a-z0-9]\\.iam\\.gserviceaccount\\.com$", var.apply_service_account))
    error_message = "apply_service_account debe ser el correo de una cuenta de servicio del proyecto (<id>@<proyecto>.iam.gserviceaccount.com)."
  }
}
