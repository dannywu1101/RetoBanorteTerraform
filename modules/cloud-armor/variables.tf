variable "project_id" {
  description = "ID del proyecto donde vivirá el balanceador global (el de la aplicación, etapa 4-projects)."
  type        = string
}

variable "env" {
  description = "Entorno: dev, qa o prod. Se usa en el nombre de la política."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.env)
    error_message = "env debe ser dev, qa o prod."
  }
}

variable "waf_rules" {
  description = "Reglas WAF preconfiguradas de OWASP (nombre => conjunto de reglas y sensibilidad 1-4). Mayor sensibilidad bloquea más, pero con más falsos positivos."
  type = map(object({
    rule_set    = string
    sensitivity = optional(number, 1)
  }))
  default = {
    sqli = { rule_set = "sqli-v33-stable" } # inyección SQL
    xss  = { rule_set = "xss-v33-stable" }  # cross-site scripting
  }

  validation {
    condition     = alltrue([for r in values(var.waf_rules) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*-v[0-9]+-(stable|canary)$", r.rule_set))])
    error_message = "rule_set debe ser un conjunto preconfigurado de Cloud Armor, p. ej. sqli-v33-stable."
  }

  validation {
    condition     = alltrue([for r in values(var.waf_rules) : r.sensitivity >= 1 && r.sensitivity <= 4])
    error_message = "sensitivity debe estar entre 1 y 4."
  }

  validation {
    condition     = length(var.waf_rules) <= 40
    error_message = "Máximo 40 reglas WAF (prioridades 1000-1039)."
  }
}

variable "waf_preview" {
  description = "true = las reglas WAF solo registran (modo preview) y no bloquean. Útil la primera semana de una app nueva para detectar falsos positivos. La regla de Log4j siempre bloquea."
  type        = bool
  default     = false
}

variable "rate_limit" {
  description = "Límite de peticiones por IP de cliente. Al pasarlo se responde 429. null = sin límite."
  type = object({
    count        = number
    interval_sec = number
  })
  default = {
    count        = 100
    interval_sec = 60
  }

  validation {
    condition     = var.rate_limit == null || try(var.rate_limit.count > 0, false)
    error_message = "rate_limit.count debe ser mayor que 0."
  }

  # Valores que acepta la API de Cloud Armor.
  validation {
    condition     = var.rate_limit == null || try(contains([10, 30, 60, 120, 180, 240, 300, 600, 900, 1200, 1800, 2700, 3600], var.rate_limit.interval_sec), false)
    error_message = "rate_limit.interval_sec debe ser 10, 30, 60, 120, 180, 240, 300, 600, 900, 1200, 1800, 2700 o 3600."
  }
}

variable "blocked_ip_ranges" {
  description = "Rangos de IP de clientes que se bloquean siempre (403), p. ej. orígenes de ataques conocidos."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.blocked_ip_ranges) <= 10 && alltrue([for c in var.blocked_ip_ranges : can(cidrhost(c, 0))])
    error_message = "blocked_ip_ranges admite hasta 10 CIDR válidos por regla."
  }
}

variable "enable_adaptive_protection" {
  description = "Activa Adaptive Protection (detección de DDoS de capa 7 con aprendizaje automático). Las funciones completas requieren Cloud Armor Enterprise."
  type        = bool
  default     = false
}

variable "log_level" {
  description = "NORMAL o VERBOSE. VERBOSE registra qué parte de la petición disparó la regla (útil al afinar el WAF)."
  type        = string
  default     = "NORMAL"

  validation {
    condition     = contains(["NORMAL", "VERBOSE"], var.log_level)
    error_message = "log_level debe ser NORMAL o VERBOSE."
  }
}
