# Pruebas del módulo cloud-armor. Usan un proveedor simulado: no tocan GCP
# ni necesitan credenciales. Las reglas son un conjunto (set), así que cada
# prueba las busca por prioridad con one([for r in ... if r.priority == N]).

mock_provider "google" {}

variables {
  project_id = "bnt-sandbox-test"
  env        = "prod"
}

run "politica_por_defecto" {
  command = plan

  assert {
    condition     = google_compute_security_policy.this.name == "bnt-prod-sec-armor-policy"
    error_message = "El nombre de la política no sigue la convención."
  }

  assert {
    condition     = toset([for r in google_compute_security_policy.this.rule : r.priority]) == toset([900, 1000, 1001, 2000, 2147483647])
    error_message = "Por defecto: Log4j (900), dos reglas WAF (1000-1001), rate limit (2000) y regla por defecto."
  }
}

run "owasp_sqli_y_xss_bloquean" {
  command = plan

  # Las reglas WAF se ordenan por nombre: sqli = 1000, xss = 1001.
  assert {
    condition     = one([for r in google_compute_security_policy.this.rule : r.match[0].expr[0].expression if r.priority == 1000]) == "evaluatePreconfiguredWaf('sqli-v33-stable', {'sensitivity': 1})"
    error_message = "La regla 1000 debe evaluar sqli-v33-stable."
  }

  assert {
    condition     = one([for r in google_compute_security_policy.this.rule : r.match[0].expr[0].expression if r.priority == 1001]) == "evaluatePreconfiguredWaf('xss-v33-stable', {'sensitivity': 1})"
    error_message = "La regla 1001 debe evaluar xss-v33-stable."
  }

  assert {
    condition     = alltrue([for r in google_compute_security_policy.this.rule : r.action == "deny(403)" && r.preview == false if contains([1000, 1001], r.priority)])
    error_message = "Las reglas WAF deben bloquear con 403 y no estar en preview."
  }
}

run "log4j_siempre_bloquea" {
  command = plan

  variables {
    waf_preview = true
  }

  assert {
    condition     = one([for r in google_compute_security_policy.this.rule : r.match[0].expr[0].expression if r.priority == 900]) == "evaluatePreconfiguredWaf('cve-canary')"
    error_message = "Debe existir la regla de Log4j (cve-canary)."
  }

  assert {
    condition     = one([for r in google_compute_security_policy.this.rule : r.preview if r.priority == 900]) == false
    error_message = "La regla de Log4j nunca debe quedar en preview."
  }

  assert {
    condition     = alltrue([for r in google_compute_security_policy.this.rule : r.preview if contains([1000, 1001], r.priority)])
    error_message = "Con waf_preview = true las reglas OWASP solo registran."
  }
}

run "rate_limit_por_ip" {
  command = plan

  assert {
    condition     = one([for r in google_compute_security_policy.this.rule : r.action if r.priority == 2000]) == "throttle"
    error_message = "El límite de peticiones debe usar la acción throttle."
  }

  assert {
    condition = one([
      for r in google_compute_security_policy.this.rule : r.rate_limit_options[0] if r.priority == 2000
    ]).exceed_action == "deny(429)"
    error_message = "Al pasar el límite se debe responder 429."
  }

  assert {
    condition = one([
      for r in google_compute_security_policy.this.rule : r.rate_limit_options[0].rate_limit_threshold[0] if r.priority == 2000
    ]).count == 100
    error_message = "El límite por defecto es de 100 peticiones."
  }

  assert {
    condition = one([
      for r in google_compute_security_policy.this.rule : r.rate_limit_options[0].enforce_on_key if r.priority == 2000
    ]) == "IP"
    error_message = "El límite se cuenta por IP de cliente."
  }
}

run "sin_rate_limit" {
  command = plan

  variables {
    rate_limit = null
  }

  assert {
    condition     = !contains([for r in google_compute_security_policy.this.rule : r.priority], 2000)
    error_message = "Con rate_limit = null no debe existir la regla 2000."
  }
}

run "regla_por_defecto_permite" {
  command = plan

  assert {
    condition     = one([for r in google_compute_security_policy.this.rule : r.action if r.priority == 2147483647]) == "allow"
    error_message = "La regla por defecto debe permitir."
  }
}

run "ips_bloqueadas" {
  command = plan

  variables {
    blocked_ip_ranges = ["198.51.100.0/24"]
  }

  assert {
    condition     = one([for r in google_compute_security_policy.this.rule : r.match[0].config[0].src_ip_ranges if r.priority == 100]) == toset(["198.51.100.0/24"])
    error_message = "Las IPs bloqueadas deben ir en la regla 100."
  }
}

run "falla_con_conjunto_waf_invalido" {
  command = plan

  variables {
    waf_rules = { sqli = { rule_set = "sqli" } }
  }

  expect_failures = [var.waf_rules]
}

run "falla_con_sensibilidad_fuera_de_rango" {
  command = plan

  variables {
    waf_rules = { sqli = { rule_set = "sqli-v33-stable", sensitivity = 9 } }
  }

  expect_failures = [var.waf_rules]
}

run "falla_con_intervalo_no_permitido" {
  command = plan

  variables {
    rate_limit = { count = 100, interval_sec = 45 }
  }

  expect_failures = [var.rate_limit]
}
