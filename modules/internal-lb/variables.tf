variable "project_id" {
  description = "Proyecto donde se crea el balanceador."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido."
  }
}

variable "env" {
  description = "Entorno del balanceador: dev, qa o prod. Se usa en los nombres (bnt-<env>-<name>-ilb-*)."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.env)
    error_message = "env debe ser dev, qa o prod."
  }
}

variable "name" {
  description = "Función del balanceador dentro del nombre (bnt-<env>-<name>-ilb-*)."
  type        = string
  default     = "app"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,24}[a-z0-9]$", var.name))
    error_message = "name debe tener 2-26 caracteres en minúsculas, dígitos y guiones, y empezar con letra."
  }
}

variable "region" {
  description = "Región del balanceador. Debe coincidir con la de la subred, la subred proxy-only y los backends."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "network" {
  description = "VPC del balanceador (salida network_self_link de network-spoke)."
  type        = string

  validation {
    condition     = length(var.network) > 0
    error_message = "network no puede estar vacía."
  }
}

variable "subnetwork" {
  description = "Subred donde vive la IP del balanceador (salida subnets[alias].self_link de network-spoke)."
  type        = string

  validation {
    condition     = length(var.subnetwork) > 0
    error_message = "subnetwork no puede estar vacía."
  }
}

variable "proxy_only_subnet" {
  description = "Subred proxy-only que ya creó network-spoke (salida proxy_only_subnets[alias]). El módulo no la crea: solo comprueba que sea de la misma región y ordena el despliegue después de ella."
  type = object({
    id     = string
    region = string
    cidr   = string
  })

  validation {
    condition     = var.proxy_only_subnet.region == var.region
    error_message = "La subred proxy-only debe estar en la misma región que el balanceador."
  }

  validation {
    condition     = can(cidrhost(var.proxy_only_subnet.cidr, 0))
    error_message = "proxy_only_subnet.cidr debe ser un CIDR IPv4 válido."
  }
}

variable "ip_address" {
  description = "IP privada fija del balanceador dentro de la subred. null = la asigna Google."
  type        = string
  default     = null

  validation {
    condition     = var.ip_address == null || can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}$", var.ip_address))
    error_message = "ip_address debe ser una dirección IPv4 válida."
  }
}

variable "backend_type" {
  description = "Tipo de backend: zonal_neg (NEG zonales de GKE, con health check) o serverless_neg (Cloud Run, sin health check)."
  type        = string
  default     = "zonal_neg"

  validation {
    condition     = contains(["zonal_neg", "serverless_neg"], var.backend_type)
    error_message = "backend_type debe ser zonal_neg o serverless_neg."
  }
}

variable "backends" {
  description = "NEG ya creados que reciben el tráfico (el módulo no los crea). Llave = alias; group = ID o self-link del NEG. max_rate_per_endpoint es obligatorio con zonal_neg y se ignora con serverless_neg."
  type = map(object({
    group                 = string
    max_rate_per_endpoint = optional(number)
  }))

  validation {
    condition     = length(var.backends) > 0
    error_message = "Debe haber al menos un backend."
  }

  validation {
    condition = var.backend_type != "zonal_neg" || alltrue([
      for b in values(var.backends) : b.max_rate_per_endpoint != null && try(b.max_rate_per_endpoint > 0, false)
    ])
    error_message = "Con zonal_neg cada backend necesita max_rate_per_endpoint mayor que 0."
  }
}

variable "backend_protocol" {
  description = "Protocolo entre el balanceador y los backends."
  type        = string
  default     = "HTTP"

  validation {
    condition     = contains(["HTTP", "HTTPS", "HTTP2"], var.backend_protocol)
    error_message = "backend_protocol debe ser HTTP, HTTPS o HTTP2."
  }
}

variable "health_check" {
  description = "Health check HTTP de los backends: obligatorio con zonal_neg y debe ser null con serverless_neg (no lo admite)."
  type = object({
    port         = number
    request_path = optional(string, "/")
  })
  default = null

  validation {
    condition     = var.backend_type != "zonal_neg" || var.health_check != null
    error_message = "Con zonal_neg hay que definir health_check (puerto de los backends)."
  }

  validation {
    condition     = var.backend_type != "serverless_neg" || var.health_check == null
    error_message = "Un NEG serverless no admite health check: deja health_check en null."
  }

  validation {
    condition     = var.health_check == null || try(var.health_check.port >= 1 && var.health_check.port <= 65535, false)
    error_message = "El puerto del health check debe estar entre 1 y 65535."
  }
}

# TODO(Banorte): certificado y dominio pendientes. El módulo no crea certificados
# ni recibe llaves privadas (no deben quedar en el estado): usa certificados
# regionales de Certificate Manager creados aparte.
variable "https_certificates" {
  description = "Certificados regionales de Certificate Manager para el listener HTTPS, con formato projects/<proyecto>/locations/<región>/certificates/<nombre>. TODO(Banorte): certificado y dominio."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.https_certificates : can(regex("^projects/[^/]+/locations/[^/]+/certificates/[^/]+$", c))])
    error_message = "Cada certificado debe tener el formato projects/<proyecto>/locations/<región>/certificates/<nombre>."
  }
}

variable "allow_plain_http" {
  description = "Crea además (o en lugar de HTTPS) un listener HTTP en el puerto 80. Solo para pruebas en dev mientras no haya certificado."
  type        = bool
  default     = false

  validation {
    condition     = var.allow_plain_http || length(var.https_certificates) > 0
    error_message = "Sin listener: da al menos un certificado en https_certificates o activa allow_plain_http."
  }
}

variable "ssl_policy" {
  description = "ID de una política SSL regional (versión mínima de TLS) para el listener HTTPS. null = la de Google por defecto."
  type        = string
  default     = null
}

variable "allow_global_access" {
  description = "Permite clientes de otras regiones (por ejemplo las oficinas por HA VPN)."
  type        = bool
  default     = false
}

variable "timeout_sec" {
  description = "Tiempo máximo de respuesta de los backends, en segundos."
  type        = number
  default     = 30

  validation {
    condition     = var.timeout_sec >= 1 && var.timeout_sec <= 86400
    error_message = "timeout_sec debe estar entre 1 y 86400."
  }
}

variable "log_sample_rate" {
  description = "Fracción de solicitudes que se registran en los logs del backend."
  type        = number
  default     = 1

  validation {
    condition     = var.log_sample_rate >= 0 && var.log_sample_rate <= 1
    error_message = "log_sample_rate debe estar entre 0 y 1."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias de Banorte. Se aplican a los recursos que las admiten (dirección y reglas de reenvío)."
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
