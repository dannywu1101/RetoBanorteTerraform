# Pruebas del módulo internal-lb. Proveedor simulado: no tocan GCP.
# En plan con el proveedor simulado los atributos calculados (IDs, IPs) no se
# conocen: solo se afirma sobre lo que viene de las variables.

mock_provider "google" {}

variables {
  project_id = "bnt-sandbox-test"
  env        = "dev"
  region     = "us-central1"

  network    = "projects/bnt-sandbox-test/global/networks/bnt-dev-net-spoke-vpc"
  subnetwork = "projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"

  proxy_only_subnet = {
    id     = "projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-proxy-snet"
    region = "us-central1"
    cidr   = "10.10.32.0/23"
  }

  backends = {
    usc1-a = {
      group                 = "projects/bnt-sandbox-test/zones/us-central1-a/networkEndpointGroups/neg-a"
      max_rate_per_endpoint = 100
    }
    usc1-b = {
      group                 = "projects/bnt-sandbox-test/zones/us-central1-b/networkEndpointGroups/neg-b"
      max_rate_per_endpoint = 100
    }
  }

  health_check = {
    port = 8080
  }

  https_certificates = ["projects/bnt-sandbox-test/locations/us-central1/certificates/cert-prueba"]

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "https_por_defecto" {
  command = plan

  assert {
    condition     = length(google_compute_region_target_https_proxy.this) == 1 && length(google_compute_region_target_http_proxy.this) == 0
    error_message = "Por defecto solo debe existir el proxy HTTPS."
  }

  assert {
    condition     = toset(keys(google_compute_forwarding_rule.this)) == toset(["https"])
    error_message = "Por defecto solo debe haber el listener https."
  }

  assert {
    condition     = google_compute_forwarding_rule.this["https"].port_range == "443" && google_compute_forwarding_rule.this["https"].load_balancing_scheme == "INTERNAL_MANAGED"
    error_message = "El listener https debe usar el puerto 443 y el esquema INTERNAL_MANAGED."
  }

  assert {
    condition     = google_compute_region_target_https_proxy.this[0].certificate_manager_certificates == tolist(var.https_certificates)
    error_message = "El proxy HTTPS debe usar los certificados de Certificate Manager recibidos."
  }
}

run "solo_http_si_se_permite" {
  command = plan

  variables {
    https_certificates = []
    allow_plain_http   = true
  }

  assert {
    condition     = length(google_compute_region_target_http_proxy.this) == 1 && length(google_compute_region_target_https_proxy.this) == 0
    error_message = "Sin certificados y con allow_plain_http solo debe existir el proxy HTTP."
  }

  assert {
    condition     = toset(keys(google_compute_forwarding_rule.this)) == toset(["http"]) && google_compute_forwarding_rule.this["http"].port_range == "80"
    error_message = "Debe haber solo el listener http en el puerto 80."
  }
}

run "http_y_https_juntos" {
  command = plan

  variables {
    allow_plain_http = true
  }

  assert {
    condition     = toset(keys(google_compute_forwarding_rule.this)) == toset(["http", "https"])
    error_message = "Con certificados y allow_plain_http debe haber los dos listeners."
  }
}

run "ip_interna_reservada" {
  command = plan

  assert {
    condition     = google_compute_address.this.address_type == "INTERNAL" && google_compute_address.this.subnetwork == var.subnetwork
    error_message = "La dirección debe ser INTERNAL y vivir en la subred indicada (sin IP pública)."
  }

  assert {
    condition     = google_compute_address.this.purpose == "SHARED_LOADBALANCER_VIP"
    error_message = "La dirección debe poder compartirse entre los listeners 80 y 443."
  }

  assert {
    condition     = google_compute_address.this.name == "bnt-dev-app-ilb-ip" && google_compute_address.this.region == "us-central1"
    error_message = "El nombre debe seguir bnt-<entorno>-<función>."
  }
}

run "ip_fija_opcional" {
  command = plan

  variables {
    ip_address = "10.10.0.50"
  }

  assert {
    condition     = google_compute_address.this.address == "10.10.0.50"
    error_message = "Si se da ip_address, la dirección reservada debe usarla."
  }
}

run "etiquetas_en_lo_que_las_admite" {
  command = plan

  assert {
    condition     = google_compute_address.this.labels == var.labels && google_compute_forwarding_rule.this["https"].labels == var.labels
    error_message = "La dirección y la regla de reenvío deben llevar las etiquetas."
  }
}

run "neg_zonal_con_health_check" {
  command = plan

  assert {
    condition     = length(google_compute_region_health_check.this) == 1 && google_compute_region_health_check.this[0].http_health_check[0].port == 8080
    error_message = "Con NEG zonal debe crearse el health check con el puerto indicado."
  }

  assert {
    condition     = google_compute_region_backend_service.this.load_balancing_scheme == "INTERNAL_MANAGED" && google_compute_region_backend_service.this.protocol == "HTTP"
    error_message = "El backend debe ser INTERNAL_MANAGED y HTTP por defecto."
  }

  assert {
    condition     = google_compute_region_backend_service.this.log_config[0].enable
    error_message = "El backend debe registrar logs."
  }
}

run "neg_serverless_sin_health_check" {
  command = plan

  variables {
    backend_type = "serverless_neg"
    health_check = null
    backends = {
      run = { group = "projects/bnt-sandbox-test/regions/us-central1/networkEndpointGroups/neg-run" }
    }
  }

  assert {
    condition     = length(google_compute_region_health_check.this) == 0
    error_message = "Un NEG serverless no admite health check."
  }

  assert {
    condition     = google_compute_region_backend_service.this.health_checks == null
    error_message = "El backend serverless no debe llevar health checks."
  }
}

run "nombres_de_la_convencion" {
  command = plan

  variables {
    env  = "prod"
    name = "web"
  }

  assert {
    condition     = google_compute_region_backend_service.this.name == "bnt-prod-web-ilb-bes" && google_compute_region_url_map.this.name == "bnt-prod-web-ilb-um"
    error_message = "Los nombres deben seguir bnt-<entorno>-<función>."
  }
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    region = "us-west1"
  }

  expect_failures = [var.region]
}

run "falla_si_proxy_only_es_de_otra_region" {
  command = plan

  variables {
    proxy_only_subnet = {
      id     = "projects/bnt-sandbox-test/regions/us-east4/subnetworks/x"
      region = "us-east4"
      cidr   = "10.30.32.0/23"
    }
  }

  expect_failures = [var.proxy_only_subnet]
}

run "falla_sin_ningun_listener" {
  command = plan

  variables {
    https_certificates = []
    allow_plain_http   = false
  }

  expect_failures = [var.allow_plain_http]
}

run "falla_con_certificado_mal_formado" {
  command = plan

  variables {
    https_certificates = ["cert-prueba"]
  }

  expect_failures = [var.https_certificates]
}

run "falla_neg_zonal_sin_health_check" {
  command = plan

  variables {
    health_check = null
  }

  expect_failures = [var.health_check]
}

run "falla_serverless_con_health_check" {
  command = plan

  variables {
    backend_type = "serverless_neg"
  }

  expect_failures = [var.health_check]
}

run "falla_neg_zonal_sin_max_rate" {
  command = plan

  variables {
    backends = {
      usc1-a = { group = "projects/bnt-sandbox-test/zones/us-central1-a/networkEndpointGroups/neg-a" }
    }
  }

  expect_failures = [var.backends]
}

run "falla_sin_backends" {
  command = plan

  variables {
    backends = {}
  }

  expect_failures = [var.backends]
}

run "falla_con_tipo_de_backend_invalido" {
  command = plan

  variables {
    backend_type = "instance_group"
  }

  expect_failures = [var.backend_type]
}

run "falla_con_ip_invalida" {
  command = plan

  variables {
    ip_address = "no-es-una-ip"
  }

  expect_failures = [var.ip_address]
}

run "falla_sin_etiqueta_obligatoria" {
  command = plan

  variables {
    labels = {
      env        = "dev"
      managed_by = "terraform"
    }
  }

  expect_failures = [var.labels]
}

run "falla_si_managed_by_no_es_terraform" {
  command = plan

  variables {
    labels = {
      env         = "dev"
      app         = "workloads"
      owner       = "gcp-desarrolladores"
      cost_center = "test"
      managed_by  = "manual"
    }
  }

  expect_failures = [var.labels]
}
