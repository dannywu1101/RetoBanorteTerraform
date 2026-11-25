variable "project_id" {
  description = "Proyecto de la VM."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "env" {
  description = "Entorno: dev, qa o prod. Se usa en los nombres."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.env)
    error_message = "env debe ser dev, qa o prod."
  }
}

variable "zone" {
  description = "Zona de la VM. Debe estar en la región de la subred y de la llave KMS."
  type        = string

  validation {
    condition     = can(regex("^(us-central1|us-east4)-[a-f]$", var.zone))
    error_message = "Solo se permiten zonas de us-central1 y us-east4."
  }
}

variable "subnetwork" {
  description = "Self-link de la subred del entorno (salida subnets[...].self_link de 3-networks)."
  type        = string

  validation {
    condition     = can(regex("/regions/[^/]+/subnetworks/[^/]+$", var.subnetwork))
    error_message = "subnetwork debe ser el self-link de una subred."
  }
}

variable "kms_key" {
  description = "Llave KMS del disco. El agente de Compute Engine debe poder usarla (en 2-security es la llave gke, que ya cifra los discos de los nodos)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "kms_key debe ser el ID completo de una llave de Cloud KMS."
  }
}

variable "machine_type" {
  description = "Tipo de máquina. En CPU, 8 vCPU y 32 GB bastan para un modelo chico. Con GPU debe ser n1-* (T4) o g2-* (L4)."
  type        = string
  default     = "e2-standard-8"
}

variable "disk_size_gb" {
  description = "Tamaño del disco (sistema, Ollama y modelos). Cuenta contra la cuota SSD_TOTAL_GB de la región."
  type        = number
  default     = 50

  validation {
    condition     = var.disk_size_gb >= 30 && var.disk_size_gb <= 500
    error_message = "disk_size_gb debe estar entre 30 y 500."
  }
}

variable "boot_image" {
  description = "Imagen del sistema. Con GPU hace falta una imagen que traiga los controladores de NVIDIA."
  type        = string
  default     = "projects/debian-cloud/global/images/family/debian-12"
}

variable "ollama_version" {
  description = "Versión de Ollama a instalar (sin la v). Cambiarla junto con ollama_sha256."
  type        = string
  default     = "0.40.17"

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.ollama_version))
    error_message = "ollama_version debe tener el formato X.Y.Z."
  }
}

variable "ollama_sha256" {
  description = "SHA-256 del archivo ollama-linux-amd64.tar.zst de esa versión (campo digest del release en GitHub)."
  type        = string
  default     = "1df9d6228bac5a22e420b242708c0d10e5b886db97bab99d446a41760f4e79af"

  validation {
    condition     = can(regex("^[0-9a-f]{64}$", var.ollama_sha256))
    error_message = "ollama_sha256 debe ser un SHA-256 en hexadecimal (64 caracteres)."
  }
}

variable "model" {
  description = "Modelo que se descarga al arrancar, con el nombre del catálogo de Ollama."
  type        = string
  default     = "llama3.2:3b"

  # Va dentro del script de arranque: solo caracteres de un nombre de modelo.
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9._/-]*(:[a-z0-9][a-z0-9._-]*)?$", var.model))
    error_message = "model debe ser un nombre de modelo de Ollama, p. ej. llama3.2:3b."
  }
}

variable "gpu_type" {
  description = "Tipo de GPU (p. ej. nvidia-l4). null = solo CPU. Requiere cuota de GPU en el proyecto."
  type        = string
  default     = null

  validation {
    condition     = var.gpu_type == null || can(regex("^nvidia-[a-z0-9-]+$", var.gpu_type))
    error_message = "gpu_type debe ser un acelerador de NVIDIA, p. ej. nvidia-l4 o nvidia-tesla-t4."
  }
}

variable "gpu_count" {
  description = "Número de GPU. 0 = solo CPU."
  type        = number
  default     = 0

  validation {
    condition     = contains([0, 1, 2, 4], var.gpu_count)
    error_message = "gpu_count debe ser 0, 1, 2 o 4."
  }

  validation {
    condition     = var.gpu_count == 0 || var.gpu_type != null
    error_message = "Con gpu_count mayor que 0 hay que indicar gpu_type."
  }

  validation {
    condition     = var.gpu_count == 0 || can(regex("^(n1|g2)-", var.machine_type))
    error_message = "Las GPU solo se pueden conectar a máquinas n1-* (T4) o g2-* (L4); las e2 no las admiten."
  }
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

# --- Acceso: nginx con token delante de Ollama ---

variable "token_kms_key" {
  description = "Llave KMS que cifra el secreto del token (en 2-security es la llave secrets del entorno, sobre la que ya tiene permiso el agente de Secret Manager). Debe estar en la región de la VM."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.token_kms_key))
    error_message = "token_kms_key debe ser el ID completo de una llave de Cloud KMS."
  }
}

variable "token_readers" {
  description = "Cuentas de servicio que pueden leer el token para llamar al LLM, p. ej. { app = \"serviceAccount:...\" }. Las llaves son fijas para que el for_each no dependa de valores que solo se conocen al aplicar."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for m in values(var.token_readers) : startswith(m, "serviceAccount:")])
    error_message = "token_readers solo acepta cuentas de servicio (serviceAccount:...), nunca personas."
  }

  validation {
    condition     = !contains(keys(var.token_readers), "vm")
    error_message = "La llave vm está reservada para la cuenta de la propia VM."
  }
}

variable "firewall_policy" {
  description = "Nombre de la política de firewall de red del entorno (salida firewall_policy_name de 3-networks). Ahí se agregan las dos reglas del puerto del LLM. No sirve con la política jerárquica."
  type        = string

  validation {
    condition     = can(regex("^[a-z]([-a-z0-9]*[a-z0-9])?$", var.firewall_policy))
    error_message = "firewall_policy debe ser el nombre de una política de firewall de red."
  }
}

variable "client_cidrs" {
  description = "Únicos rangos que pueden entrar al puerto del LLM (en dev, el rango de pods de GKE). El resto de la red, aunque sea del mismo entorno, se niega."
  type        = list(string)

  validation {
    condition     = length(var.client_cidrs) > 0 && alltrue([for c in var.client_cidrs : can(cidrhost(c, 0))])
    error_message = "client_cidrs debe tener al menos un CIDR IPv4 válido."
  }

  validation {
    condition     = alltrue([for c in var.client_cidrs : !can(cidrhost(c, 0)) || tonumber(split("/", c)[1]) >= 8])
    error_message = "client_cidrs no puede abrir el LLM a internet (prefijo menor que /8, p. ej. 0.0.0.0/0)."
  }
}

# CIS 1.6 y 1.8: la cuenta que corre terraform apply recibe Service Account
# User solo sobre la cuenta que crea este módulo, no sobre todo el proyecto.
variable "apply_service_account" {
  description = "Correo de la cuenta que ejecuta terraform apply (salida apply_service_account de 0-bootstrap). Recibe roles/iam.serviceAccountUser solo sobre la cuenta de la VM que crea este módulo."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]@[a-z][a-z0-9-]{4,28}[a-z0-9]\\.iam\\.gserviceaccount\\.com$", var.apply_service_account))
    error_message = "apply_service_account debe ser el correo de una cuenta de servicio del proyecto (<id>@<proyecto>.iam.gserviceaccount.com)."
  }
}
