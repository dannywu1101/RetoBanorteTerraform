# Pruebas del módulo network-hub. Usan un proveedor simulado: no tocan GCP
# ni necesitan credenciales.

mock_provider "google" {}

variables {
  project_id = "bnt-sandbox-test"
  subnets = {
    usc1 = { region = "us-central1", cidr = "10.0.0.0/24" }
    use4 = { region = "us-east4", cidr = "10.0.1.0/24" }
  }
  onprem_cidrs = ["192.168.0.0/16"]
  labels = {
    env         = "common"
    app         = "network"
    owner       = "gcp-red-admins"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "vpc_del_hub" {
  command = plan

  assert {
    condition     = google_compute_network.this.name == "bnt-common-net-hub-vpc"
    error_message = "El nombre de la VPC no sigue la convención."
  }

  assert {
    condition     = google_compute_network.this.routing_mode == "GLOBAL"
    error_message = "La VPC del hub debe usar routing GLOBAL."
  }

  assert {
    condition     = google_compute_network.this.auto_create_subnetworks == false
    error_message = "La VPC no debe crear subredes automáticas."
  }
}

run "subredes_con_pga_y_flow_logs" {
  command = plan

  assert {
    condition     = length(google_compute_subnetwork.this) == 2
    error_message = "Se esperaban 2 subredes en el hub."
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
}

run "router_y_dns_entrante" {
  command = plan

  assert {
    condition     = google_compute_router.vpn.bgp[0].asn == 64514
    error_message = "El ASN del Cloud Router debe ser 64514."
  }

  assert {
    condition     = google_dns_policy.inbound.enable_inbound_forwarding == true
    error_message = "La política DNS debe habilitar el reenvío entrante."
  }

  assert {
    condition     = length(google_dns_managed_zone.onprem_forwarding) == 0
    error_message = "Sin dominio on-prem no debe crearse la zona de reenvío."
  }
}

run "zona_de_reenvio_onprem" {
  command = plan

  variables {
    onprem_dns_domain  = "banorte.onprem."
    onprem_dns_servers = ["192.168.0.53"]
  }

  assert {
    condition     = google_dns_managed_zone.onprem_forwarding[0].dns_name == "banorte.onprem."
    error_message = "La zona de reenvío debe apuntar al dominio on-prem."
  }

  assert {
    condition     = google_dns_managed_zone.onprem_forwarding[0].labels["managed_by"] == "terraform"
    error_message = "La zona debe llevar las etiquetas obligatorias."
  }
}

run "vip_restringida_por_defecto" {
  command = plan

  assert {
    condition     = google_compute_route.googleapis.dest_range == "199.36.153.4/30"
    error_message = "Por defecto la ruta debe apuntar a restricted.googleapis.com."
  }
}

run "falla_si_se_solapa_con_onprem" {
  command = plan

  variables {
    subnets = {
      usc1 = { region = "us-central1", cidr = "192.168.10.0/24" }
    }
  }

  expect_failures = [google_compute_network.this]
}

run "falla_si_dos_subredes_se_solapan" {
  command = plan

  variables {
    subnets = {
      usc1 = { region = "us-central1", cidr = "10.0.0.0/24" }
      use4 = { region = "us-east4", cidr = "10.0.0.128/25" }
    }
  }

  expect_failures = [google_compute_network.this]
}

run "falla_con_rango_publico" {
  command = plan

  variables {
    subnets = {
      usc1 = { region = "us-central1", cidr = "8.8.8.0/24" }
    }
  }

  expect_failures = [var.subnets]
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    subnets = {
      euw1 = { region = "europe-west1", cidr = "10.0.2.0/24" }
    }
  }

  expect_failures = [var.subnets]
}

run "falla_sin_etiquetas_obligatorias" {
  command = plan

  variables {
    labels = { env = "common" }
  }

  expect_failures = [var.labels]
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
