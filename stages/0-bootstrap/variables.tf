variable "project_id" {
  description = "Proyecto semilla donde viven el estado y la identidad del pipeline. En sandbox es el proyecto de pruebas; en landing zone, el proyecto bootstrap. Esta etapa no crea proyectos."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto de GCP válido (6-30 caracteres, minúsculas, dígitos y guiones)."
  }
}

variable "region" {
  description = "Región del bucket de estado y de su llave KMS (deben coincidir)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "Solo se permiten las regiones us-central1 y us-east4."
  }
}

variable "state_bucket_name" {
  description = "Nombre del bucket de estado. null = bnt-common-tfstate-<número de proyecto>, que es único en todo GCS."
  type        = string
  default     = null

  validation {
    condition     = var.state_bucket_name == null || can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.state_bucket_name))
    error_message = "El nombre del bucket debe tener 3-63 caracteres: minúsculas, dígitos y guiones."
  }
}

variable "state_noncurrent_versions" {
  description = "Cuántas versiones anteriores de cada archivo de estado se conservan (para recuperarse de un estado dañado)."
  type        = number
  default     = 10

  validation {
    condition     = var.state_noncurrent_versions >= 3 && var.state_noncurrent_versions <= 100
    error_message = "Conserva entre 3 y 100 versiones."
  }
}

variable "key_rotation_period" {
  description = "Cada cuánto rota la llave KMS del estado, en segundos con sufijo s. CLAUDE.md fija 90 días como máximo (7776000s)."
  type        = string
  default     = "7776000s" # 90 días

  validation {
    condition     = can(regex("^[0-9]+s$", var.key_rotation_period)) && try(tonumber(trimsuffix(var.key_rotation_period, "s")) >= 86400 && tonumber(trimsuffix(var.key_rotation_period, "s")) <= 7776000, false)
    error_message = "La rotación debe estar entre 1 día (86400s) y 90 días (7776000s)."
  }
}

variable "github_repository" {
  description = "Repositorio de GitHub (dueño/nombre) cuyo pipeline puede autenticarse en GCP. Cualquier otro repositorio es rechazado."
  type        = string
  default     = "dannywu1101/RetoBanorteTerraform"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository debe tener el formato dueño/repositorio."
  }
}

# IDs numéricos del dueño y del repositorio en GitHub (no cambian aunque se
# renombren). GitHub los incluye en el claim sub con "immutable subject":
#   repo:<dueño>@<id dueño>/<repo>@<id repo>:ref:refs/heads/main
# Se obtienen con: gh api repos/<dueño>/<repo> -q '.owner.id, .id'
variable "github_repository_owner_id" {
  description = "ID numérico del dueño del repositorio en GitHub."
  type        = string
  default     = "163672449"

  validation {
    condition     = can(regex("^[0-9]+$", var.github_repository_owner_id))
    error_message = "github_repository_owner_id debe ser numérico."
  }
}

variable "github_repository_id" {
  description = "ID numérico del repositorio en GitHub."
  type        = string
  default     = "1451926069"

  validation {
    condition     = can(regex("^[0-9]+$", var.github_repository_id))
    error_message = "github_repository_id debe ser numérico."
  }
}

variable "apply_branch" {
  description = "Única rama que puede usar la cuenta de apply. Los pull requests solo obtienen la cuenta de plan (lectura)."
  type        = string
  default     = "main"

  validation {
    condition     = can(regex("^[A-Za-z0-9._/-]+$", var.apply_branch))
    error_message = "apply_branch debe ser un nombre de rama válido."
  }
}

# TODO(equipo): agregar el usuario de GitHub de Fernando cuando sea colaborador.
variable "apply_actors" {
  description = "Usuarios de GitHub del equipo que pueden disparar un terraform apply (al hacer merge o push a la rama principal). Cualquier otro usuario es rechazado por GCP."
  type        = list(string)
  default     = ["dannywu1101", "gmonmarr", "mcardenas3"]

  validation {
    condition     = length(var.apply_actors) > 0 && alltrue([for a in var.apply_actors : can(regex("^[A-Za-z0-9-]{1,39}$", a))])
    error_message = "apply_actors debe tener al menos un usuario de GitHub válido."
  }
}

# Lo que el pipeline necesita para aplicar 3-networks. Se agregarán roles al
# llegar a 2-security y 5-workloads. Nunca roles/owner ni roles/editor.
variable "apply_sa_roles" {
  description = "Roles de proyecto de la cuenta que ejecuta terraform apply desde la rama principal."
  type        = list(string)
  default = [
    "roles/compute.networkAdmin",            # VPC, subredes, routers, NAT, VPN, peering
    "roles/compute.securityAdmin",           # políticas de firewall y Cloud Armor
    "roles/ids.admin",                       # endpoints de Cloud IDS
    "roles/compute.packetMirroringAdmin",    # permiso de espejado sobre las subredes de prod
    "roles/dns.admin",                       # zonas y políticas DNS
    "roles/servicenetworking.networksAdmin", # Private Service Access
    "roles/secretmanager.secretAccessor",    # leer la clave de la VPN real
    # 2-security
    "roles/cloudkms.admin",                     # keyrings, llaves y sus permisos
    "roles/secretmanager.admin",                # crear el secreto de la VPN (no su valor)
    "roles/serviceusage.serviceUsageAdmin",     # habilitar APIs y crear service agents
    "roles/cloudkms.publicKeyViewer",           # leer la llave pública de firma de imágenes
    "roles/binaryauthorization.attestorsAdmin", # attestor de Binary Authorization y sus permisos
    "roles/binaryauthorization.policyEditor",   # política de Binary Authorization
    "roles/containeranalysis.admin",            # nota de las firmas y sus permisos
    "roles/artifactregistry.admin",             # repositorio de imágenes y sus permisos
    "roles/gkehub.admin",                       # fleet y Config Sync (GitOps de prod)
    # 5-workloads
    "roles/container.admin", # clústeres GKE
    "roles/cloudsql.admin",  # instancias, bases y usuarios IAM
    "roles/storage.admin",   # buckets de datos
    # Crea las cuentas de la app y de los nodos y se da Service Account User
    # solo sobre cada una (CIS 1.6 y 1.8: nunca a nivel de proyecto).
    "roles/iam.serviceAccountAdmin",
    "roles/compute.instanceAdmin.v1", # VM del servidor LLM (ADR 0015)
    "roles/redis.admin",              # Memorystore (incluye leer la contraseña de AUTH, ADR 0017)
    "roles/file.editor",              # instancias de Filestore
    "roles/run.admin",                # servicios de Cloud Run y sus invocadores
    # 6-observability
    "roles/logging.configWriter", # sinks de logs
    "roles/monitoring.editor",    # alertas, canales y tableros
  ]

  validation {
    condition     = length(setintersection(toset(var.apply_sa_roles), toset(["roles/owner", "roles/editor", "roles/viewer"]))) == 0
    error_message = "La cuenta del pipeline no puede tener roles básicos (owner, editor, viewer)."
  }

  # CIS 1.6 y 1.8: actuar como otra cuenta se da por cuenta (en 5-workloads,
  # modules/gke, llm-server y cloud-run), nunca sobre todo el proyecto.
  validation {
    condition     = length(setintersection(toset(var.apply_sa_roles), toset(["roles/iam.serviceAccountUser", "roles/iam.serviceAccountTokenCreator"]))) == 0
    error_message = "La cuenta del pipeline no puede tener Service Account User ni Token Creator a nivel de proyecto (CIS 1.6 y 1.8): se dan sobre cada cuenta."
  }
}

variable "plan_sa_roles" {
  description = "Roles de proyecto de la cuenta de solo lectura que ejecuta terraform plan en los pull requests."
  type        = list(string)
  # Roles de lectura específicos: los roles básicos (viewer) dan lectura a todo
  # el proyecto y CIS pide no usarlos (CKV_GCP_117).
  default = [
    "roles/compute.viewer",                      # redes, firewall, VPN, Cloud Armor
    "roles/ids.viewer",                          # endpoints de Cloud IDS
    "roles/dns.reader",                          # zonas y políticas DNS
    "roles/secretmanager.viewer",                # metadatos de secretos (no su valor)
    "roles/cloudkms.viewer",                     # 2-security: keyrings y llaves
    "roles/cloudkms.publicKeyViewer",            # 2-security: llave pública de firma de imágenes
    "roles/binaryauthorization.attestorsViewer", # 2-security: attestor
    "roles/binaryauthorization.policyViewer",    # 2-security: política de Binary Authorization
    "roles/containeranalysis.notes.viewer",      # 2-security: nota de las firmas
    "roles/artifactregistry.reader",             # 2-security: repositorio de imágenes
    "roles/gkehub.viewer",                       # 5-workloads: fleet y Config Sync
    "roles/serviceusage.serviceUsageViewer",
    "roles/container.viewer",     # 5-workloads: GKE
    "roles/cloudsql.viewer",      # 5-workloads: Cloud SQL
    "roles/redis.viewer",         # 5-workloads: Memorystore (no lee la contraseña de AUTH)
    "roles/file.viewer",          # 5-workloads: Filestore
    "roles/run.viewer",           # 5-workloads: Cloud Run
    "roles/iam.securityReviewer", # leer políticas IAM (llaves, cuentas, proyecto)
    "roles/logging.viewer",       # 6-observability: sinks
    "roles/monitoring.viewer",    # 6-observability: alertas y tableros
  ]

  validation {
    condition     = length(setintersection(toset(var.plan_sa_roles), toset(["roles/owner", "roles/editor", "roles/viewer"]))) == 0
    error_message = "La cuenta de plan no puede tener roles básicos (owner, editor, viewer)."
  }
}

# TODO(equipo): los grupos gcp-* aún no existen (pendiente 4 de CLAUDE.md).
variable "state_admin_groups" {
  description = "Grupos (correo) que administran el bucket de estado, p. ej. gcp-red-admins@banorte.com. Permisos solo a grupos, nunca a personas."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for g in var.state_admin_groups : can(regex("^[^@\\s]+@[^@\\s]+\\.[a-z]{2,}$", g))])
    error_message = "state_admin_groups debe contener correos de grupo válidos."
  }
}

# TODO(equipo): grupo gcp-seguridad-admins.
variable "kms_admin_groups" {
  description = "Grupos (correo) que administran la llave KMS del estado."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for g in var.kms_admin_groups : can(regex("^[^@\\s]+@[^@\\s]+\\.[a-z]{2,}$", g))])
    error_message = "kms_admin_groups debe contener correos de grupo válidos."
  }
}

# CIS 2.1 pide los tres tipos. Los logs de acceso a datos se cobran por volumen
# ingerido: quitar DATA_READ (el más voluminoso) baja el costo pero deja de
# cumplir el control. El valor por defecto cumple.
variable "audit_log_types" {
  description = "Tipos de log de auditoría que se registran para todos los servicios del proyecto. CIS 2.1 exige los tres (ADMIN_READ, DATA_READ, DATA_WRITE); quitar alguno baja el volumen de logs pero incumple el control."
  type        = set(string)
  default     = ["ADMIN_READ", "DATA_READ", "DATA_WRITE"]

  validation {
    condition     = length(var.audit_log_types) > 0 && length(setsubtract(var.audit_log_types, ["ADMIN_READ", "DATA_READ", "DATA_WRITE"])) == 0
    error_message = "audit_log_types debe tener al menos un tipo y solo admite ADMIN_READ, DATA_READ y DATA_WRITE."
  }
}

variable "app" {
  description = "Etiqueta app."
  type        = string
  default     = "bootstrap"
}

variable "owner" {
  description = "Etiqueta owner."
  type        = string
  default     = "gcp-seguridad-admins"
}

# TODO(equipo): centro de costo real; no se asume un valor.
variable "cost_center" {
  description = "Etiqueta cost_center."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,63}$", var.cost_center))
    error_message = "cost_center debe usar solo minúsculas, dígitos, guiones o guion bajo (regla de etiquetas de GCP)."
  }
}
