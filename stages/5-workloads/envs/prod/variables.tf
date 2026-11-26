variable "state_bucket" {
  description = "Bucket de estado (salida state_bucket de 0-bootstrap); de ahí se leen 3-networks y 2-security."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.state_bucket))
    error_message = "state_bucket debe ser un nombre de bucket válido."
  }
}

variable "sql_tier" {
  description = "Tamaño de Cloud SQL de prod: máquina dedicada (2 vCPU, 7.5 GB), necesaria para alta disponibilidad."
  type        = string
  default     = "db-custom-2-7680"
}

# Solo para el sandbox: tras borrar prod en un simulacro, su nombre de Cloud SQL
# queda bloqueado unos 7 días. Se pasa con -var; en operación normal va vacío.
variable "sql_name_suffix" {
  description = "Sufijo opcional del nombre de Cloud SQL de prod. Vacío = bnt-prod-app-sql."
  type        = string
  default     = ""
}

variable "deletion_protection" {
  description = "Protección contra borrado del clúster y de la base. true en prod; para destruir prod en el sandbox hay que pasarla a false a propósito."
  type        = bool
  default     = true
}

# Clúster de DR en us-east4 (dr.tf). Apagado: cuesta mientras existe y en el
# sandbox no cabe en la cuota junto con dev y el clúster principal. Se enciende
# para el simulacro de DR y se apaga al terminar.
variable "dr_cluster_enabled" {
  description = "Crea el clúster GKE de DR de prod en us-east4 (bnt-prod-app-gke-dr). false = no existe."
  type        = bool
  default     = true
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

# Digest del paquete de manifiestos que corre prod (lo imprime el workflow
# Build en su resumen). null = todavía no se ha aprobado ninguno y Config Sync
# no se configura.
variable "gitops_package_digest" {
  description = "Digest (sha256:...) del paquete aprobado para prod. Cambiarlo por pull request es promover a prod."
  type        = string
  # Paquete del Build 45719176917 (lanzado a mano el 25 nov 2026): segunda
  # imagen demo firmada, para medir la convergencia de un cambio de digest.
  # Antes: sha256:ddf21807c577eb01f35eda328df287c585f905842c0c79ab462697d120af6a4d (Build 45718833508).
  default = "sha256:e0fa01d821d0fc828f54961f5d6b00567aa3c0645487ab24c7c35766c8f6d748"
}

# Endpoint DNS del plano de control abierto a internet, protegido con IAM
# (ADR 0013, sección Prod). Abre los dos clústeres de prod (el principal y el de
# DR si existe). Es para un simulacro o una prueba, no para desplegar: el
# despliegue normal de prod es por GitOps (ADR 0014). El pipeline lo enciende
# con la variable de repo PROD_DNS_ENDPOINT = true, sin tocar código; se apaga
# borrándola (o poniéndola en false) y volviendo a correr el Apply.
variable "dns_endpoint_external_access" {
  description = "Abre el endpoint DNS del plano de control de los clústeres de prod a tráfico desde fuera de Google Cloud. El acceso se controla con IAM; el endpoint por IP no cambia. false = cerrado."
  type        = bool
  default     = false
  nullable    = false
}

# Acceso temporal a kubectl para una prueba o un simulacro. Se pasa con -var al
# aplicar y se vuelve a aplicar vacío al terminar; nunca se deja en un tfvars.
# El despliegue normal de prod NO usa esto: es por GitOps (ADR 0014).
variable "master_authorized_cidrs" {
  description = "IP individuales (/32) que pueden usar kubectl contra el clúster. Vacío = nadie desde internet."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.master_authorized_cidrs : can(cidrhost(c, 0)) && endswith(c, "/32")])
    error_message = "master_authorized_cidrs solo acepta IP individuales con /32; nunca rangos ni 0.0.0.0/0."
  }
}
