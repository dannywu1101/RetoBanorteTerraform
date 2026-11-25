# Pruebas de la raíz envs/shared: los tres modos de la VPN y el cableado entre
# el hub y la VPC simulada. Proveedores simulados: no tocan GCP.

mock_provider "google" {}
mock_provider "random" {}

# Los valores simulados son cadenas cortas; el módulo exige >= 20 caracteres.
override_resource {
  target = random_password.vpn_sim
  values = { result = "clave-simulada-de-prueba-1234567890" }
}

override_data {
  target = data.google_secret_manager_secret_version.vpn
  values = { secret_data = "clave-real-de-prueba-1234567890" }
}

variables {
  hub_project_id = "bnt-sandbox-test"
  cost_center    = "test"
}

run "sin_vpn_por_defecto" {
  command = plan

  assert {
    condition     = local.vpn_mode == "none" && length(module.vpn_hub) == 0 && length(module.vpn_sim) == 0
    error_message = "Por defecto no debe crearse ninguna VPN."
  }

  assert {
    condition     = length(google_compute_network.sim) == 0
    error_message = "Sin simulación no debe existir la VPC simulada."
  }
}

run "simulacion_on_prem" {
  command = plan

  variables {
    enable_onprem_simulation = true
  }

  assert {
    condition     = google_compute_network.sim[0].name == "bnt-sim-onprem-vpc"
    error_message = "La VPC simulada debe llamarse bnt-sim-onprem-vpc."
  }

  assert {
    condition     = google_compute_subnetwork.sim[0].ip_cidr_range == "192.168.0.0/24"
    error_message = "La subred simulada debe estar en 192.168.0.0/24."
  }

  # Control CIS 3.8: la subred simulada también registra todos los flujos.
  assert {
    condition     = google_compute_subnetwork.sim[0].log_config[0].flow_sampling == 1
    error_message = "La subred simulada debe muestrear todos los flujos (1.0)."
  }

  assert {
    condition     = google_compute_router.sim[0].bgp[0].asn == 65001
    error_message = "El router simulado debe usar el ASN on-prem."
  }

  assert {
    condition     = length(module.vpn_hub) == 1 && length(module.vpn_sim) == 1
    error_message = "La simulación necesita los dos lados de la VPN."
  }

  # Las IPs link-local de los dos lados deben ser complementarias.
  assert {
    condition     = module.vpn_hub[0].bgp_sessions["0"].local_ip == module.vpn_sim[0].bgp_sessions["0"].peer_ip
    error_message = "La IP BGP del hub debe ser el peer del lado simulado."
  }

  assert {
    condition     = module.vpn_sim[0].bgp_sessions["0"].peer_asn == 64514 && module.vpn_hub[0].bgp_sessions["0"].peer_asn == 65001
    error_message = "Cada lado debe apuntar al ASN del otro."
  }

  assert {
    condition     = contains(local.vpn_advertised_ranges, "35.199.192.0/19") && contains(local.vpn_advertised_ranges, "10.30.0.0/16")
    error_message = "El hub debe anunciar los spokes y el rango de Cloud DNS."
  }

  assert {
    condition     = contains(google_compute_firewall.sim["allow-dns-from-cloud-dns"].source_ranges, "35.199.192.0/19")
    error_message = "El DNS simulado debe aceptar consultas de Cloud DNS."
  }
}

run "vpn_real_lee_el_secreto_de_secret_manager" {
  command = plan

  variables {
    onprem_vpn_peer_ips  = ["203.0.113.10", "203.0.113.11"]
    vpn_shared_secret_id = "projects/bnt-sandbox-test/secrets/vpn-psk"
  }

  assert {
    condition     = local.vpn_mode == "external" && length(module.vpn_hub) == 1 && length(module.vpn_sim) == 0
    error_message = "La VPN real solo crea el lado del hub."
  }

  assert {
    condition     = length(data.google_secret_manager_secret_version.vpn) == 1 && length(random_password.vpn_sim) == 0
    error_message = "La VPN real lee el secreto de Secret Manager y no genera uno."
  }
}

run "falla_con_los_dos_modos" {
  command = plan

  variables {
    enable_onprem_simulation = true
    onprem_vpn_peer_ips      = ["203.0.113.10"]
  }

  expect_failures = [var.onprem_vpn_peer_ips]
}

run "falla_vpn_real_sin_secreto" {
  command = plan

  variables {
    onprem_vpn_peer_ips = ["203.0.113.10"]
  }

  expect_failures = [var.vpn_shared_secret_id]
}

# --- Logs de consultas DNS en la VPC simulada (control CIS 2.12) ---

run "sin_simulacion_no_hay_politica_dns_simulada" {
  command = plan

  assert {
    condition     = length(google_dns_policy.sim) == 0
    error_message = "Sin simulación no debe crearse la política de DNS de la VPC simulada."
  }
}

run "simulacion_registra_consultas_dns" {
  command = plan

  variables {
    enable_onprem_simulation = true
  }

  # El id de la red es calculado; se fija para comprobar la liga en el plan.
  override_resource {
    target          = google_compute_network.sim
    override_during = plan
    values          = { id = "projects/bnt-sandbox-test/global/networks/bnt-sim-onprem-vpc" }
  }

  assert {
    condition     = length(google_dns_policy.sim) == 1
    error_message = "Con simulación debe existir una política de DNS para la VPC simulada."
  }

  assert {
    condition     = google_dns_policy.sim[0].enable_logging == true
    error_message = "La política de DNS de la VPC simulada debe registrar las consultas."
  }

  assert {
    condition     = google_dns_policy.sim[0].enable_inbound_forwarding == false
    error_message = "La VPC simulada no debe abrir reenvío entrante de DNS."
  }

  assert {
    condition     = one(google_dns_policy.sim[0].networks[*].network_url) == google_compute_network.sim[0].id
    error_message = "La política de DNS debe estar ligada a la VPC simulada."
  }
}
