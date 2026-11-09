# Pruebas del módulo firewall. Usan un proveedor simulado: no tocan GCP
# ni necesitan credenciales.

mock_provider "google" {}

variables {
  project_id      = "bnt-sandbox-test"
  env             = "prod"
  network_id      = "projects/bnt-sandbox-test/global/networks/bnt-prod-net-spoke-vpc"
  internal_cidrs  = ["10.30.0.0/16"]
  other_env_cidrs = ["10.10.0.0/16", "10.20.0.0/16"]
  onprem_cidrs    = ["192.168.0.0/16"]
}

run "politica_de_red_por_defecto" {
  command = plan

  assert {
    condition     = length(google_compute_network_firewall_policy.this) == 1
    error_message = "Por defecto debe crearse una política de red."
  }

  assert {
    condition     = length(google_compute_firewall_policy.this) == 0
    error_message = "Sin use_hierarchical_policy no debe crearse política jerárquica."
  }

  assert {
    condition     = google_compute_network_firewall_policy.this[0].name == "bnt-prod-net-fw-policy"
    error_message = "El nombre de la política no sigue la convención."
  }
}

run "existe_deny_all_con_la_prioridad_mas_baja" {
  command = plan

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["deny-all-ingress"].action == "deny"
    error_message = "Debe existir la regla deny-all."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["deny-all-ingress"].match[0].src_ip_ranges == tolist(["0.0.0.0/0"])
    error_message = "El deny-all debe cubrir 0.0.0.0/0."
  }

  # Número mayor = prioridad más baja: ninguna otra regla puede quedar después.
  assert {
    condition = alltrue([
      for name, r in google_compute_network_firewall_policy_rule.this :
      r.priority < google_compute_network_firewall_policy_rule.this["deny-all-ingress"].priority
      if name != "deny-all-ingress"
    ])
    error_message = "El deny-all debe ser la regla de prioridad más baja."
  }
}

run "iap_y_health_checks" {
  command = plan

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["allow-iap-admin"].match[0].src_ip_ranges == tolist(["35.235.240.0/20"])
    error_message = "La regla de IAP debe usar el rango 35.235.240.0/20."
  }

  assert {
    condition     = toset(google_compute_network_firewall_policy_rule.this["allow-iap-admin"].match[0].layer4_configs[0].ports) == toset(["22", "3389"])
    error_message = "IAP solo debe abrir tcp:22 y tcp:3389."
  }

  assert {
    condition     = toset(google_compute_network_firewall_policy_rule.this["allow-health-checks"].match[0].src_ip_ranges) == toset(["35.191.0.0/16", "130.211.0.0/22"])
    error_message = "La regla de health checks debe usar los rangos de Google."
  }
}

run "niega_los_otros_entornos_antes_que_cualquier_allow" {
  command = plan

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["deny-other-envs"].action == "deny"
    error_message = "Debe negarse el ingreso desde los otros entornos."
  }

  assert {
    condition     = toset(google_compute_network_firewall_policy_rule.this["deny-other-envs"].match[0].src_ip_ranges) == toset(["10.10.0.0/16", "10.20.0.0/16"])
    error_message = "El deny debe cubrir los /16 de dev y qa."
  }

  assert {
    condition = alltrue([
      for name, r in google_compute_network_firewall_policy_rule.this :
      r.priority > google_compute_network_firewall_policy_rule.this["deny-other-envs"].priority
      if r.action == "allow"
    ])
    error_message = "El deny entre entornos debe evaluarse antes que cualquier allow."
  }
}

run "todas_las_reglas_registran" {
  command = plan

  assert {
    condition     = alltrue([for r in google_compute_network_firewall_policy_rule.this : r.enable_logging])
    error_message = "Todas las reglas deben tener logging activado."
  }
}

run "onprem_cerrado_sin_puertos" {
  command = plan

  assert {
    condition     = !contains(keys(google_compute_network_firewall_policy_rule.this), "allow-onprem")
    error_message = "Sin puertos definidos, on-prem no debe tener regla de entrada."
  }
}

run "onprem_solo_puertos_definidos" {
  command = plan

  variables {
    onprem_allowed_ports = [{ protocol = "tcp", ports = ["443"] }]
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["allow-onprem"].match[0].src_ip_ranges == tolist(["192.168.0.0/16"])
    error_message = "La regla de on-prem debe usar el bloque de la oficina."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["allow-onprem"].match[0].layer4_configs[0].ports == tolist(["443"])
    error_message = "On-prem solo debe alcanzar los puertos definidos."
  }
}

run "politica_jerarquica" {
  command = plan

  variables {
    use_hierarchical_policy = true
    folder_id               = "folders/123456789012"
  }

  assert {
    condition     = length(google_compute_firewall_policy.this) == 1 && length(google_compute_network_firewall_policy.this) == 0
    error_message = "En modo jerárquico solo debe crearse la política de carpeta."
  }

  assert {
    condition     = google_compute_firewall_policy_rule.this["deny-all-ingress"].action == "deny"
    error_message = "La política jerárquica también debe tener deny-all."
  }

  assert {
    condition     = length(google_compute_network_firewall_policy_rule.this) == 0
    error_message = "En modo jerárquico no deben crearse reglas de política de red."
  }
}

run "falla_jerarquica_sin_carpeta" {
  command = plan

  variables {
    use_hierarchical_policy = true
  }

  expect_failures = [var.folder_id]
}

run "falla_si_onprem_pide_todos_los_protocolos" {
  command = plan

  variables {
    onprem_allowed_ports = [{ protocol = "all" }]
  }

  expect_failures = [var.onprem_allowed_ports]
}

run "falla_regla_extra_con_prioridad_reservada" {
  command = plan

  variables {
    extra_ingress_rules = {
      abre-todo = {
        priority    = 100
        action      = "allow"
        description = "intenta saltarse el deny entre entornos"
        src_ranges  = ["10.10.0.0/16"]
        layer4      = [{ protocol = "all" }]
      }
    }
  }

  expect_failures = [var.extra_ingress_rules]
}
