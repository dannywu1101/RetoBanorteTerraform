variable "project_id" {
  description = "ID del proyecto del spoke de prod. null = usar el proyecto del hub (modo sandbox). Esta etapa no crea proyectos."
  type        = string
  default     = null
}

variable "state_bucket" {
  description = "Bucket GCS con el estado remoto (etapa 0-bootstrap). null = leer el estado local de envs/shared."
  type        = string
  default     = null
}

# TODO(Banorte): plan de direccionamiento pendiente de confirmar. Ver docs/red/plan-ip.md.
variable "subnets" {
  description = "Subredes de prod con sus rangos secundarios para GKE."
  type = map(object({
    region           = string
    cidr             = string
    secondary_ranges = optional(map(string), {})
  }))
  default = {
    usc1 = {
      region = "us-central1"
      cidr   = "10.30.0.0/20"
      secondary_ranges = {
        gke-pods     = "10.30.64.0/18"
        gke-services = "10.30.128.0/20"
      }
    }
    # DR (Diagrama 2). Rangos de GKE para el clúster de DR, tomados del espacio
    # libre del /16 de prod (10.30.144.0 - 10.30.239.255, docs/red/plan-ip.md).
    # Pods en /19 y no en /18 como us-central1 (ADR 0003): en ese espacio no
    # cabe un /18 alineado (10.30.192.0/18 pisaría el rango de PSA,
    # 10.30.240.0/20). Un /19 da 8 192 IP: 128 nodos de Autopilot (un /26 por
    # nodo). Quedan libres 10.30.192.0/19 (contiguo, para ampliar los pods) y
    # 10.30.224.0/20.
    # TODO(Banorte): confirmar junto con el resto del plan de direccionamiento.
    use4 = {
      region = "us-east4"
      cidr   = "10.30.16.0/20"
      secondary_ranges = {
        gke-pods     = "10.30.160.0/19"
        gke-services = "10.30.144.0/20"
      }
    }
  }
}

variable "proxy_only_subnets" {
  description = "Subredes proxy-only de prod para balanceadores internos L7."
  type = map(object({
    region = string
    cidr   = string
  }))
  default = {
    usc1 = { region = "us-central1", cidr = "10.30.32.0/23" }
    use4 = { region = "us-east4", cidr = "10.30.34.0/23" } # DR
  }
}

variable "psa_cidr" {
  description = "Rango de Private Service Access de prod. null = no crear la conexión (requiere la API servicenetworking habilitada)."
  type        = string
  default     = "10.30.240.0/20"
}

variable "onprem_allowed_ports" {
  description = "Protocolos y puertos que la oficina puede alcanzar en prod. Vacío = ninguno."
  type = list(object({
    protocol = string
    ports    = optional(list(string), [])
  }))
  default = []
}

# TODO(Banorte): requiere permisos de organización (pendiente 2 de CLAUDE.md).
variable "use_hierarchical_firewall" {
  description = "true = política de firewall jerárquica en la carpeta prod. false = política de red en la VPC."
  type        = bool
  default     = false
}

variable "folder_id" {
  description = "Carpeta prod (folders/<número>), salida de la etapa 1-org. Solo si use_hierarchical_firewall = true."
  type        = string
  default     = null
}

variable "app" {
  description = "Etiqueta app."
  type        = string
  default     = "network"
}

variable "owner" {
  description = "Etiqueta owner: grupo dueño de la red del entorno."
  type        = string
  default     = "gcp-red-admins"
}

# TODO(equipo): centro de costo real; no se asume un valor.
variable "cost_center" {
  description = "Etiqueta cost_center."
  type        = string
}
