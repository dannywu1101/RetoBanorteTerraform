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

# Con la simulación encendida, las VMs leen la llave de dev (2-security) y la
# cuenta de apply (0-bootstrap) del estado remoto; aquí se simulan.
override_data {
  target = data.terraform_remote_state.security
  values = {
    outputs = {
      kms_keys = {
        dev-usc1 = {
          gke = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gke"
        }
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.bootstrap
  values = {
    outputs = {
      apply_service_account = "bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com"
    }
  }
}

variables {
  hub_project_id = "bnt-sandbox-test"
  cost_center    = "test"
  state_bucket   = "bnt-common-tfstate-test"
  # Explícito: un PR de prueba puede encender la simulación por defecto un rato
  # y otro la vuelve a apagar. Las pruebas que la necesitan la encienden.
  enable_onprem_simulation = false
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

# --- Hosts de la oficina simulada (DNS en 192.168.0.53 y host de prueba) ---

run "hosts_oficina_apagados_por_defecto" {
  command = plan

  # Explícito: un PR de prueba puede encender la simulación un rato.
  variables {
    enable_onprem_simulation = false
  }

  assert {
    condition     = length(google_compute_instance.sim) == 0 && length(google_service_account.sim_vm) == 0
    error_message = "Sin simulación no debe existir ninguna VM ni cuenta de la oficina simulada."
  }

  assert {
    condition     = length(data.terraform_remote_state.security) == 0 && length(data.terraform_remote_state.bootstrap) == 0
    error_message = "Sin simulación no se debe leer ningún estado remoto nuevo."
  }

  assert {
    condition     = local.effective_dns_domain == null && length(local.effective_dns_servers) == 0 && output.onprem_dns_domain == null
    error_message = "Sin simulación el hub no debe reenviar ningún dominio."
  }
}

run "hosts_oficina_encendidos" {
  command = plan

  variables {
    enable_onprem_simulation = true
  }

  assert {
    condition     = length(google_compute_instance.sim) == 2 && google_compute_instance.sim["dns"].name == "bnt-sim-onprem-dns" && google_compute_instance.sim["host"].name == "bnt-sim-onprem-host"
    error_message = "Deben crearse exactamente el DNS y el host de prueba con la convención de nombres."
  }

  assert {
    condition     = google_compute_instance.sim["dns"].network_interface[0].network_ip == "192.168.0.53" && google_compute_instance.sim["host"].network_interface[0].network_ip == "192.168.0.10"
    error_message = "El DNS debe tener la IP 192.168.0.53 y el host la 192.168.0.10."
  }

  assert {
    condition     = alltrue([for i in google_compute_instance.sim : length(i.network_interface[0].access_config) == 0])
    error_message = "Ninguna VM puede tener IP pública."
  }

  assert {
    condition     = alltrue([for i in google_compute_instance.sim : i.shielded_instance_config[0].enable_secure_boot && i.shielded_instance_config[0].enable_vtpm && i.shielded_instance_config[0].enable_integrity_monitoring])
    error_message = "Las VMs deben ser Shielded VM."
  }

  assert {
    condition     = alltrue([for i in google_compute_instance.sim : i.boot_disk[0].initialize_params[0].type == "pd-standard" && i.boot_disk[0].initialize_params[0].size == 10])
    error_message = "El disco debe ser pd-standard de 10 GB (el SSD del sandbox está casi lleno)."
  }

  assert {
    condition     = alltrue([for i in google_compute_instance.sim : endswith(i.boot_disk[0].kms_key_self_link, "/cryptoKeys/gke")])
    error_message = "El disco debe cifrarse con CMEK (llave gke de dev)."
  }

  assert {
    condition     = alltrue([for i in google_compute_instance.sim : i.machine_type == "e2-micro" && i.metadata["enable-oslogin"] == "TRUE" && i.metadata["block-project-ssh-keys"] == "TRUE" && i.metadata["serial-port-enable"] == "FALSE"])
    error_message = "Deben ser e2-micro con OS Login, sin llaves SSH de proyecto y sin consola serie interactiva."
  }

  assert {
    condition     = alltrue([for i in google_compute_instance.sim : alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : contains(keys(i.labels), k)]) && i.labels["env"] == "sim" && i.labels["managed_by"] == "terraform"])
    error_message = "Las VMs deben llevar las 5 etiquetas obligatorias, con env = sim."
  }

  assert {
    condition     = length(google_service_account.sim_vm) == 1 && google_service_account.sim_vm[0].account_id == "bnt-sim-onprem-vm" && length(google_service_account_iam_member.sim_apply_act_as) == 1
    error_message = "Debe existir una cuenta propia, y la de apply debe poder actuar como ella."
  }

  assert {
    condition     = strcontains(google_compute_instance.sim["dns"].metadata_startup_script, "DNS-OFICINA") && strcontains(google_compute_instance.sim["host"].metadata_startup_script, "HOST-OFICINA")
    error_message = "Los scripts de arranque deben instalar los servidores con sus marcadores de registro."
  }
}

run "hub_reenvia_la_zona_simulada_solo_con_simulacion" {
  command = plan

  variables {
    enable_onprem_simulation = true
  }

  assert {
    condition     = local.effective_dns_domain == "oficina.bnt.internal." && local.effective_dns_servers == tolist(["192.168.0.53"])
    error_message = "Con la simulación el hub debe reenviar oficina.bnt.internal. a 192.168.0.53."
  }

  assert {
    condition     = output.onprem_dns_domain == "oficina.bnt.internal."
    error_message = "La salida onprem_dns_domain debe dar el dominio efectivo para que dev cree su zona de peering."
  }
}

run "dominio_real_tiene_prioridad_sobre_el_simulado" {
  command = plan

  variables {
    enable_onprem_simulation = true
    onprem_dns_domain        = "banorte.onprem."
    onprem_dns_servers       = ["192.168.0.99"]
  }

  assert {
    condition     = local.effective_dns_domain == "banorte.onprem." && local.effective_dns_servers == tolist(["192.168.0.99"])
    error_message = "Un dominio definido a mano no debe pisarse con el simulado."
  }
}

run "falla_simulacion_sin_state_bucket" {
  command = plan

  variables {
    enable_onprem_simulation = true
    state_bucket             = null
  }

  expect_failures = [var.state_bucket]
}

run "falla_dominio_simulado_sin_punto_final" {
  command = plan

  variables {
    sim_dns_domain = "oficina.bnt.internal"
  }

  expect_failures = [var.sim_dns_domain]
}
