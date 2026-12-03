variable "project_id" {
  description = "Proyecto donde vive el clúster (en sandbox, el mismo de la red)."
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

# Para un segundo clúster en el mismo proyecto (el de DR de prod): sin sufijo
# chocarían el nombre del clúster y el de la cuenta de los nodos.
variable "name_suffix" {
  description = "Sufijo opcional del nombre del clúster (bnt-<env>-app-gke-<sufijo>) y de la cuenta de sus nodos. Vacío = nombres de la convención."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^([a-z0-9]{1,8})?$", var.name_suffix))
    error_message = "name_suffix admite hasta 8 minúsculas o dígitos, sin guiones."
  }
}

variable "region" {
  description = "Región del clúster regional (Autopilot siempre es regional)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "network_self_link" {
  description = "Self-link de la VPC del entorno (salida network_self_link de 3-networks)."
  type        = string
}

variable "subnet_self_link" {
  description = "Self-link de la subred donde viven los nodos (salida subnets[...].self_link de 3-networks)."
  type        = string
}

variable "pods_range_name" {
  description = "Nombre del rango secundario para los pods (reservado en 3-networks)."
  type        = string
  default     = "gke-pods"
}

variable "services_range_name" {
  description = "Nombre del rango secundario para los services (reservado en 3-networks)."
  type        = string
  default     = "gke-services"
}

variable "secrets_kms_key" {
  description = "Llave KMS (salida kms_keys[...][\"gke\"] de 2-security) que cifra los Secrets de Kubernetes en etcd."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.secrets_kms_key))
    error_message = "secrets_kms_key debe ser el ID completo de una llave de Cloud KMS."
  }
}

variable "master_authorized_cidrs" {
  description = "Rangos que pueden hablar con el plano de control del clúster. Vacío = solo desde dentro de Google (el pipeline usa la API de GKE, no kubectl)."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.master_authorized_cidrs : can(cidrhost(c, 0)) && c != "0.0.0.0/0"])
    error_message = "master_authorized_cidrs debe contener CIDR válidos y nunca 0.0.0.0/0."
  }
}

variable "dns_endpoint_external_access" {
  description = "Permite llegar al plano de control por su endpoint DNS desde fuera de Google Cloud (p. ej. GitHub Actions). El acceso se sigue controlando con IAM; el endpoint por IP no cambia. false = solo desde dentro de Google Cloud."
  type        = bool
  default     = false
}

variable "release_channel" {
  description = "Canal de versiones de GKE: REGULAR (recomendado) o STABLE."
  type        = string
  default     = "REGULAR"

  validation {
    condition     = contains(["REGULAR", "STABLE"], var.release_channel)
    error_message = "release_channel debe ser REGULAR o STABLE."
  }
}

variable "deletion_protection" {
  description = "Impide borrar el clúster con terraform destroy. true en prod; false en dev para poder apagar el sandbox."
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
  description = "Correo de la cuenta que ejecuta terraform apply (salida apply_service_account de 0-bootstrap). Recibe roles/iam.serviceAccountUser solo sobre la cuenta de los nodos que crea este módulo."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]@[a-z][a-z0-9-]{4,28}[a-z0-9]\\.iam\\.gserviceaccount\\.com$", var.apply_service_account))
    error_message = "apply_service_account debe ser el correo de una cuenta de servicio del proyecto (<id>@<proyecto>.iam.gserviceaccount.com)."
  }
}

variable "encrypt_boot_disks" {
  description = "Cifra los discos de arranque de Autopilot con secrets_kms_key. Se configura al crear el clúster."
  type        = bool
  default     = false
}
