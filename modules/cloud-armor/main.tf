# Política de Cloud Armor para el balanceador global (paso 2 del Diagrama 3:
# "WAF OWASP, bots, DDoS"). Este módulo solo crea la política; se asocia al
# backend service del balanceador en el sprint 6, cuando haya backends.
#
# Orden de evaluación (menor prioridad = se evalúa antes):
#   100        IPs bloqueadas
#   900        Log4j (CVE-2021-44228), siempre bloquea
#   1000-1039  reglas WAF de OWASP (sqli, xss, ...)
#   2000       límite de peticiones por IP
#   2147483647 regla por defecto: permitir

locals {
  waf_rule_list = [for name in sort(keys(var.waf_rules)) : merge(var.waf_rules[name], { name = name })]
}

resource "google_compute_security_policy" "this" {
  # Falso positivo comprobado: checkov 3.4.3 no ve las reglas fijas cuando el
  # recurso también tiene bloques dynamic "rule" (sin los dynamic, la misma regla
  # pasa CKV_GCP_73). La regla de Log4j sí existe (prioridad 900, sin preview) y
  # la prueba "log4j_siempre_bloquea" de tests/ lo verifica en cada corrida.
  #checkov:skip=CKV_GCP_73:Falso positivo con bloques dynamic; la regla cve-canary existe y la cubre terraform test
  project     = var.project_id
  name        = "bnt-${var.env}-sec-armor-policy"
  description = "WAF OWASP y rate limiting para el balanceador global de ${var.env}"
  type        = "CLOUD_ARMOR"

  advanced_options_config {
    # Permite que el WAF inspeccione el cuerpo JSON de las APIs.
    json_parsing = "STANDARD"
    log_level    = var.log_level
  }

  dynamic "adaptive_protection_config" {
    for_each = var.enable_adaptive_protection ? [1] : []
    content {
      layer_7_ddos_defense_config {
        enable = true
      }
    }
  }

  dynamic "rule" {
    for_each = length(var.blocked_ip_ranges) > 0 ? [1] : []
    content {
      priority    = 100
      action      = "deny(403)"
      description = "IPs bloqueadas"
      match {
        versioned_expr = "SRC_IPS_V1"
        config {
          src_ip_ranges = var.blocked_ip_ranges
        }
      }
    }
  }

  # Regla escrita a mano (no con dynamic) para que nunca se pueda poner en
  # preview ni quitar por accidente: Log4Shell es explotable con una sola petición.
  rule {
    priority    = 900
    action      = "deny(403)"
    description = "CVE-2021-44228 (Log4Shell)"
    preview     = false
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('cve-canary')"
      }
    }
  }

  dynamic "rule" {
    for_each = local.waf_rule_list
    content {
      priority    = 1000 + rule.key
      action      = "deny(403)"
      description = "OWASP: ${rule.value.name} (${rule.value.rule_set})"
      preview     = var.waf_preview
      match {
        expr {
          expression = "evaluatePreconfiguredWaf('${rule.value.rule_set}', {'sensitivity': ${rule.value.sensitivity}})"
        }
      }
    }
  }

  # "throttle": las peticiones por encima del límite reciben 429; las demás pasan.
  dynamic "rule" {
    for_each = var.rate_limit == null ? [] : [var.rate_limit]
    content {
      priority    = 2000
      action      = "throttle"
      description = "Límite de ${rule.value.count} peticiones cada ${rule.value.interval_sec} s por IP"
      match {
        versioned_expr = "SRC_IPS_V1"
        config {
          src_ip_ranges = ["*"]
        }
      }
      rate_limit_options {
        conform_action = "allow"
        exceed_action  = "deny(429)"
        enforce_on_key = "IP"
        rate_limit_threshold {
          count        = rule.value.count
          interval_sec = rule.value.interval_sec
        }
      }
    }
  }

  # GCP exige una regla en la prioridad máxima. Se permite porque el filtrado de
  # red ya ocurre detrás (firewall deny-all); aquí solo se quitan peticiones malas.
  rule {
    priority    = 2147483647
    action      = "allow"
    description = "Regla por defecto"
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
  }
}
