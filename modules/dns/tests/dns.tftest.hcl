# Pruebas del módulo dns. Usan un proveedor simulado: no tocan GCP
# ni necesitan credenciales.

mock_provider "google" {}

variables {
  project_id     = "bnt-sandbox-test"
  env            = "qa"
  network_id     = "projects/bnt-sandbox-test/global/networks/bnt-qa-net-spoke-vpc"
  hub_network_id = "projects/bnt-sandbox-test/global/networks/bnt-common-net-hub-vpc"
  labels = {
    env         = "qa"
    app         = "network"
    owner       = "gcp-red-admins"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "zona_privada_del_entorno" {
  command = plan

  assert {
    condition     = google_dns_managed_zone.private.dns_name == "qa.gcp.bnt.internal."
    error_message = "La zona privada debe ser <env>.gcp.bnt.internal."
  }

  assert {
    condition     = google_dns_managed_zone.private.visibility == "private"
    error_message = "La zona del entorno debe ser privada."
  }

  # Visible para el spoke y para el hub (la oficina resuelve a través del hub).
  assert {
    condition     = length(google_dns_managed_zone.private.private_visibility_config[0].networks) == 2
    error_message = "La zona del entorno debe ser visible para el spoke y para el hub."
  }

  assert {
    condition     = google_dns_managed_zone.private.labels["managed_by"] == "terraform"
    error_message = "La zona debe llevar las etiquetas obligatorias."
  }
}

run "googleapis_por_vip_restringida" {
  command = plan

  assert {
    condition     = google_dns_managed_zone.googleapis.dns_name == "googleapis.com."
    error_message = "Debe existir la zona privada googleapis.com."
  }

  assert {
    condition     = google_dns_record_set.googleapis_vip.name == "restricted.googleapis.com."
    error_message = "Por defecto se usa restricted.googleapis.com."
  }

  assert {
    condition     = toset(google_dns_record_set.googleapis_vip.rrdatas) == toset(["199.36.153.4", "199.36.153.5", "199.36.153.6", "199.36.153.7"])
    error_message = "La VIP restringida es 199.36.153.4/30."
  }

  assert {
    condition     = google_dns_record_set.googleapis_wildcard.rrdatas == tolist(["restricted.googleapis.com."])
    error_message = "El comodín *.googleapis.com debe apuntar a la VIP."
  }
}

run "googleapis_por_vip_privada" {
  command = plan

  variables {
    googleapis_vip = "private"
  }

  assert {
    condition     = google_dns_record_set.googleapis_vip.name == "private.googleapis.com."
    error_message = "Con googleapis_vip = private se usa private.googleapis.com."
  }

  assert {
    condition     = contains(google_dns_record_set.googleapis_vip.rrdatas, "199.36.153.8")
    error_message = "La VIP privada es 199.36.153.8/30."
  }
}

run "sin_dominio_onprem_no_hay_peering" {
  command = plan

  assert {
    condition     = length(google_dns_managed_zone.onprem_peering) == 0
    error_message = "Sin dominio on-prem no debe crearse la zona de peering."
  }
}

run "zona_de_peering_hacia_el_hub" {
  command = plan

  variables {
    onprem_dns_domain = "banorte.onprem."
  }

  assert {
    condition     = google_dns_managed_zone.onprem_peering[0].dns_name == "banorte.onprem."
    error_message = "La zona de peering debe cubrir el dominio on-prem."
  }

  assert {
    condition     = google_dns_managed_zone.onprem_peering[0].peering_config[0].target_network[0].network_url == var.hub_network_id
    error_message = "El peering DNS debe apuntar a la VPC del hub."
  }
}

run "sin_hub_la_zona_solo_la_ve_el_spoke" {
  command = plan

  variables {
    hub_network_id = null
  }

  assert {
    condition     = length(google_dns_managed_zone.private.private_visibility_config[0].networks) == 1
    error_message = "Sin hub la zona solo debe ser visible para el spoke."
  }
}

run "falla_peering_sin_hub" {
  command = plan

  variables {
    hub_network_id    = null
    onprem_dns_domain = "banorte.onprem."
  }

  expect_failures = [var.onprem_dns_domain]
}

run "falla_dominio_sin_punto_final" {
  command = plan

  variables {
    onprem_dns_domain = "banorte.onprem"
  }

  expect_failures = [var.onprem_dns_domain]
}
