variable "state_bucket" {
  description = "Bucket de estado (salida state_bucket de 0-bootstrap); de ahí se leen 3-networks y 2-security."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.state_bucket))
    error_message = "state_bucket debe ser un nombre de bucket válido."
  }
}

variable "sql_tier" {
  description = "Tamaño de Cloud SQL. dev usa la máquina compartida más chica (barata, sin HA)."
  type        = string
  default     = "db-f1-micro"
}

# Sufijo propio de la base de dev. NO se llama sql_name_suffix a propósito: los
# workflows ponen TF_VAR_sql_name_suffix (el de prod) en el env de todo el
# workflow, y una variable con ese nombre aquí renombraría (reemplazaría) la
# base de dev al levantar prod (docs/runbooks/analisis-destroy-dev.md, sección 6).
# Vacío = bnt-dev-app-sql, el nombre de hoy: cambiarlo con la base viva la
# reemplaza. Se cambia en el mismo PR que recrea dev, después del destroy,
# porque el nombre borrado queda bloqueado unos 7 días.
variable "dev_sql_name_suffix" {
  description = "Sufijo opcional del nombre de Cloud SQL de dev. Vacío = bnt-dev-app-sql. Cambiarlo con la base viva la reemplaza."
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^([a-z0-9]{1,8})?$", var.dev_sql_name_suffix))
    error_message = "dev_sql_name_suffix admite hasta 8 minúsculas o dígitos, sin guiones."
  }
}

variable "deletion_protection" {
  description = "Protección contra borrado del clúster y de la base. false en dev para poder apagar el sandbox."
  type        = bool
  default     = false
}

variable "app" {
  description = "Etiqueta app."
  type        = string
  default     = "workloads"
}

variable "owner" {
  description = "Etiqueta owner."
  type        = string
  default     = "gcp-desarrolladores"
}

# TODO(equipo): centro de costo real; no se asume un valor.
variable "cost_center" {
  description = "Etiqueta cost_center."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,63}$", var.cost_center))
    error_message = "cost_center debe usar solo minúsculas, dígitos, guiones o guion bajo."
  }
}

# Acceso temporal a kubectl (p. ej. una prueba). Se pasa con -var al aplicar y
# se vuelve a aplicar vacío al terminar; nunca se deja en un tfvars.
variable "master_authorized_cidrs" {
  description = "IP individuales (/32) que pueden usar kubectl contra el clúster. Vacío = nadie desde internet (ADR 0009)."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.master_authorized_cidrs : can(cidrhost(c, 0)) && endswith(c, "/32")])
    error_message = "master_authorized_cidrs solo acepta IP individuales con /32; nunca rangos ni 0.0.0.0/0."
  }
}

# El workflow Build despliega la imagen firmada entrando por el endpoint DNS
# del clúster con la cuenta bnt-common-deploy (ADR 0013). En prod queda apagado
# hasta que Banorte defina su modelo de despliegue.
variable "deploy_from_pipeline" {
  description = "Abre el endpoint DNS del plano de control para que el pipeline despliegue. El acceso se controla con IAM."
  type        = bool
  default     = true
}

# Servidor LLM (ADR 0015). Cuesta mientras existe, así que queda apagado;
# se enciende con un PR que ponga true (unos 5 min hasta que contesta).
variable "llm_server_enabled" {
  description = "Crea la VM del servidor de modelos de lenguaje. false la borra."
  type        = bool
  default     = false
}

# Sonda hacia la oficina simulada. Necesita enable_onprem_simulation = true en
# 3-networks/shared. Cuesta unos centavos por hora mientras existe.
variable "onprem_probe_enabled" {
  description = "Crea la VM bnt-dev-app-onprem-probe, que prueba DNS, ping y HTTP hacia la oficina simulada y deja el resultado en la consola serie (marcador PRUEBA-ONPREM). false la borra."
  type        = bool
  default     = false
}

variable "llm_model" {
  description = "Modelo de Ollama que sirve la VM. Cambiarlo recrea la VM."
  type        = string
  default     = "llama3.2:3b"
}

variable "llm_machine_type" {
  description = "Tipo de máquina del servidor LLM. 4 vCPU es lo que cabe en la cuota del sandbox (CPUS_ALL_REGIONS = 12)."
  type        = string
  default     = "e2-standard-4"
}

# Memorystore (ADR 0017). Cuesta mientras existe.
variable "redis_enabled" {
  description = "Crea la instancia de Redis (Memorystore) de dev. false la borra."
  type        = bool
  default     = false
}

# Cloud Run. null = apagado. El digest sale del resumen del workflow Build.
# OJO: el Build debe haber firmado también la imagen de la plataforma (lo hace
# desde el PR #63); Cloud Run comprueba esa firma, no la del índice.
variable "run_image_digest" {
  description = "Digest (sha256:...) de la imagen demo firmada que corre en Cloud Run. null = no se crea el servicio."
  type        = string
  default     = null

  validation {
    condition     = var.run_image_digest == null || can(regex("^sha256:[0-9a-f]{64}$", var.run_image_digest))
    error_message = "run_image_digest debe ser un digest sha256:<64 hex>, no una etiqueta."
  }
}

# Balanceador interno hacia Cloud Run. Cuesta mientras existe.
variable "ilb_enabled" {
  description = "Crea el balanceador interno de dev delante de Cloud Run. Exige run_image_digest. false lo borra."
  type        = bool
  default     = false

  validation {
    condition     = !var.ilb_enabled || var.run_image_digest != null
    error_message = "El balanceador apunta a Cloud Run: no se puede encender con run_image_digest en null."
  }
}

# true desde que dev se recrea (regla 4). Cambiarlo con el clúster vivo lo
# recrea: este cambio solo se fusiona después de destruir dev.
variable "gke_boot_disk_cmek_enabled" {
  description = "Activa CMEK para discos de arranque en la creación de GKE. Un clúster existente puede requerir recreación."
  type        = bool
  default     = true
}
