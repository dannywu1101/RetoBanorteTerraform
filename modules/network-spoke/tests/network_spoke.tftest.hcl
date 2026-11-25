# Pruebas del módulo network-spoke. Usan un proveedor simulado: no tocan GCP
# ni necesitan credenciales.

mock_provider "google" {}

variables {
  project_id = "bnt-sandbox-test"
  env        = "prod"

  subnets = {
    usc1 = {
      region = "us-central1"
      cidr   = "10.30.0.0/20"
      secondary_ranges = {
        gke-pods     = "10.30.64.0/18"
        gke-services = "10.30.128.0/20"
      }
    }
    use4 = {
      region = "us-east4"
      cidr   = "10.30.16.0/20"
    }
  }

  proxy_only_subnets = {
    usc1 = { region = "us-central1", cidr = "10.30.32.0/23" }
    use4 = { region = "us-east4", cidr = "10.30.34.0/23" }
  }

  psa_cidr = "10.30.240.0/20"

  hub_network_self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-common-net-hub-vpc"
  hub_network_name      = "bnt-common-net-hub-vpc"
  hub_cidr              = "10.0.0.0/16"
  onprem_cidrs          = ["192.168.0.0/16"]
  other_env_cidrs       = ["10.10.0.0/16", "10.20.0.0/16"]

  labels = {
    env         = "prod"
    app         = "network"
    owner       = "gcp-red-admins"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "vpc_del_spoke" {
  command = plan

  assert {
    condition     = google_compute_network.this.name == "bnt-prod-net-spoke-vpc"
    error_message = "El nombre de la VPC no sigue la convención."
  }

  assert {
    condition     = google_compute_network.this.routing_mode == "GLOBAL"
    error_message = "La VPC del spoke debe usar routing GLOBAL."
  }
}

run "subredes_con_pga_y_flow_logs" {
  command = plan

  assert {
    condition     = length(google_compute_subnetwork.this) == 2
    error_message = "Prod debe tener 2 subredes (us-central1 y DR en us-east4)."
  }

  assert {
    condition     = alltrue([for s in google_compute_subnetwork.this : s.private_ip_google_access])
    error_message = "Todas las subredes deben tener Private Google Access."
  }

  assert {
    condition     = alltrue([for s in google_compute_subnetwork.this : s.log_config[0].flow_sampling == 1])
    error_message = "Los flow logs deben muestrear todos los flujos (1.0) por defecto: control CIS 3.8."
  }

  assert {
    condition     = alltrue([for s in google_compute_subnetwork.this : s.log_config[0].metadata == "INCLUDE_ALL_METADATA"])
    error_message = "Los flow logs deben incluir todos los metadatos."
  }

  assert {
    condition     = toset([for r in google_compute_subnetwork.this["usc1"].secondary_ip_range : r.range_name]) == toset(["gke-pods", "gke-services"])
    error_message = "La subred principal debe reservar los rangos secundarios de GKE."
  }
}

# Control CIS 2.12: Cloud DNS registra las consultas de todas las VPC.
run "logs_de_dns_activos_por_defecto" {
  command = plan

  assert {
    condition     = length(google_dns_policy.logging) == 1
    error_message = "El spoke debe tener una política de DNS por defecto."
  }

  assert {
    condition     = google_dns_policy.logging[0].enable_logging == true
    error_message = "La política de DNS del spoke debe registrar las consultas."
  }

  assert {
    condition     = google_dns_policy.logging[0].name == "bnt-prod-net-spoke-dns-logging-policy"
    error_message = "El nombre de la política de DNS no sigue la convención."
  }

  # El reenvío entrante es cosa del hub: la oficina pregunta ahí, no en los spokes.
  assert {
    condition     = google_dns_policy.logging[0].enable_inbound_forwarding == false
    error_message = "La política del spoke no debe abrir reenvío entrante."
  }

  assert {
    condition     = length(google_dns_policy.logging[0].networks) == 1
    error_message = "La política de DNS debe aplicarse a la VPC del spoke y solo a ella."
  }
}

run "logs_de_dns_se_pueden_apagar" {
  command = plan

  variables {
    enable_dns_logging = false
  }

  assert {
    condition     = length(google_dns_policy.logging) == 0
    error_message = "Con enable_dns_logging = false no debe crearse la política de DNS."
  }
}

run "subredes_proxy_only" {
  command = plan

  assert {
    condition     = alltrue([for s in google_compute_subnetwork.proxy_only : s.purpose == "REGIONAL_MANAGED_PROXY" && s.role == "ACTIVE"])
    error_message = "Las subredes proxy-only deben tener propósito REGIONAL_MANAGED_PROXY y rol ACTIVE."
  }
}

run "cloud_nat_en_cada_region" {
  command = plan

  assert {
    condition     = toset(keys(google_compute_router_nat.this)) == toset(["us-central1", "us-east4"])
    error_message = "Debe existir un Cloud NAT por cada región con subredes."
  }

  assert {
    condition     = alltrue([for n in google_compute_router_nat.this : n.nat_ip_allocate_option == "AUTO_ONLY"])
    error_message = "El NAT debe usar IPs administradas por Google."
  }

  assert {
    condition     = alltrue([for n in google_compute_router_nat.this : n.log_config[0].enable])
    error_message = "El NAT debe tener logging activado."
  }
}

run "flags_del_peering" {
  command = plan

  assert {
    condition     = google_compute_network_peering.spoke_to_hub.import_custom_routes == true
    error_message = "El lado spoke debe importar rutas custom."
  }

  assert {
    condition     = google_compute_network_peering.spoke_to_hub.export_custom_routes == false
    error_message = "El lado spoke no debe exportar rutas custom."
  }

  assert {
    condition     = google_compute_network_peering.hub_to_spoke.export_custom_routes == true
    error_message = "El lado hub debe exportar rutas custom."
  }

  assert {
    condition     = google_compute_network_peering.hub_to_spoke.name == "bnt-common-net-hub-to-prod-peer"
    error_message = "El peering del lado hub no sigue la convención de nombres."
  }
}

run "private_service_access" {
  command = plan

  assert {
    condition     = google_compute_global_address.psa[0].address == "10.30.240.0" && google_compute_global_address.psa[0].prefix_length == 20
    error_message = "El rango PSA no coincide con el plan de IPs."
  }

  assert {
    condition     = google_compute_global_address.psa[0].purpose == "VPC_PEERING"
    error_message = "El rango PSA debe tener propósito VPC_PEERING."
  }

  assert {
    condition     = google_service_networking_connection.psa[0].service == "servicenetworking.googleapis.com"
    error_message = "La conexión PSA debe ser con servicenetworking."
  }
}

run "sin_shared_vpc_en_sandbox" {
  command = plan

  assert {
    condition     = length(google_compute_shared_vpc_host_project.this) == 0
    error_message = "En sandbox no debe activarse Shared VPC."
  }
}

run "shared_vpc_en_landing_zone" {
  command = plan

  variables {
    enable_shared_vpc_host = true
  }

  assert {
    condition     = length(google_compute_shared_vpc_host_project.this) == 1
    error_message = "En landing zone el proyecto debe ser host de Shared VPC."
  }
}

run "falla_si_se_solapa_con_onprem" {
  command = plan

  variables {
    subnets = {
      usc1 = { region = "us-central1", cidr = "192.168.4.0/22" }
    }
    proxy_only_subnets = {}
    psa_cidr           = null
  }

  expect_failures = [google_compute_network.this]
}

run "falla_si_se_solapa_con_otro_entorno" {
  command = plan

  variables {
    psa_cidr = "10.20.240.0/20"
  }

  expect_failures = [google_compute_network.this]
}

run "falla_si_se_solapa_con_el_hub" {
  command = plan

  variables {
    proxy_only_subnets = {
      usc1 = { region = "us-central1", cidr = "10.0.32.0/23" }
    }
  }

  expect_failures = [google_compute_network.this]
}

run "falla_si_rangos_propios_se_solapan" {
  command = plan

  variables {
    psa_cidr = "10.30.64.0/20" # cae dentro del rango de pods
  }

  expect_failures = [google_compute_network.this]
}

run "falla_con_rango_publico" {
  command = plan

  variables {
    subnets = {
      usc1 = { region = "us-central1", cidr = "34.10.0.0/20" }
    }
  }

  expect_failures = [var.subnets]
}

run "falla_con_entorno_desconocido" {
  command = plan

  variables {
    env = "staging"
  }

  expect_failures = [var.env]
}

# Control CIS 3.8: muestreo completo por defecto; la variable permite bajarlo
# hasta el mínimo de la especificación de Banorte (0.5), nunca menos.
run "flow_logs_se_pueden_bajar_al_minimo" {
  command = plan

  variables {
    flow_log_sampling = 0.5
  }

  assert {
    condition     = alltrue([for s in google_compute_subnetwork.this : s.log_config[0].flow_sampling == 0.5])
    error_message = "flow_log_sampling debe poder bajarse a 0.5."
  }
}

run "falla_con_muestreo_menor_al_minimo" {
  command = plan

  variables {
    flow_log_sampling = 0.4
  }

  expect_failures = [var.flow_log_sampling]
}
