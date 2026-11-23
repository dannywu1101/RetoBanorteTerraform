# Pruebas del módulo gke. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  project_id        = "bnt-sandbox-test"
  env               = "prod"
  network_self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-prod-net-spoke-vpc"
  subnet_self_link  = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-prod-net-spoke-usc1-snet"
  secrets_kms_key   = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/gke"
  labels = {
    env         = "prod"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "autopilot_privado_y_cifrado" {
  command = plan

  assert {
    condition     = google_container_cluster.this.enable_autopilot && google_container_cluster.this.name == "bnt-prod-app-gke"
    error_message = "Debe ser un clúster Autopilot con el nombre de la convención."
  }

  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_nodes
    error_message = "Los nodos no deben tener IP pública."
  }

  assert {
    condition     = google_container_cluster.this.database_encryption[0].state == "ENCRYPTED" && google_container_cluster.this.database_encryption[0].key_name == var.secrets_kms_key
    error_message = "Los Secrets de Kubernetes deben cifrarse con la llave propia."
  }

  assert {
    condition     = google_container_cluster.this.ip_allocation_policy[0].cluster_secondary_range_name == "gke-pods" && google_container_cluster.this.ip_allocation_policy[0].services_secondary_range_name == "gke-services"
    error_message = "Pods y services deben usar los rangos reservados en 3-networks."
  }

  assert {
    condition     = length(google_container_cluster.this.master_authorized_networks_config[0].cidr_blocks) == 0
    error_message = "Por defecto nadie desde internet puede usar el plano de control."
  }

  assert {
    condition     = google_container_cluster.this.binary_authorization[0].evaluation_mode == "PROJECT_SINGLETON_POLICY_ENFORCE"
    error_message = "El clúster debe aplicar la política de Binary Authorization del proyecto (solo imágenes firmadas)."
  }

  assert {
    condition     = google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].allow_external_traffic == false
    error_message = "Por defecto el endpoint DNS no debe aceptar tráfico desde fuera de Google Cloud."
  }

  assert {
    condition     = google_container_cluster.this.deletion_protection
    error_message = "Por defecto el clúster debe estar protegido contra borrado."
  }
}

run "nodos_con_cuenta_propia_y_minimo_privilegio" {
  command = plan

  assert {
    condition     = google_service_account.nodes.account_id == "bnt-prod-gke-nodes"
    error_message = "Los nodos deben usar una cuenta propia."
  }

  assert {
    condition     = length(setintersection(toset(keys(google_project_iam_member.nodes)), toset(["roles/owner", "roles/editor", "roles/viewer"]))) == 0
    error_message = "La cuenta de los nodos no debe tener roles básicos."
  }
}

run "falla_con_plano_de_control_abierto_a_internet" {
  command = plan

  variables {
    master_authorized_cidrs = ["0.0.0.0/0"]
  }

  expect_failures = [var.master_authorized_cidrs]
}

run "falla_con_llave_mal_escrita" {
  command = plan

  variables {
    secrets_kms_key = "gke"
  }

  expect_failures = [var.secrets_kms_key]
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    region = "europe-west1"
  }

  expect_failures = [var.region]
}

run "endpoint_dns_abierto_solo_si_se_pide" {
  command = plan

  variables {
    dns_endpoint_external_access = true
  }

  assert {
    condition     = google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].allow_external_traffic
    error_message = "Con dns_endpoint_external_access el pipeline debe poder entrar por el endpoint DNS."
  }

  assert {
    condition     = length(google_container_cluster.this.master_authorized_networks_config[0].cidr_blocks) == 0
    error_message = "Abrir el endpoint DNS no debe abrir el endpoint por IP: la lista de redes sigue vacía."
  }
}
