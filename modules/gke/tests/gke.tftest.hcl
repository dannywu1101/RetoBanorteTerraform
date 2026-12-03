# Pruebas del módulo gke. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  project_id            = "bnt-sandbox-test"
  env                   = "prod"
  network_self_link     = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-prod-net-spoke-vpc"
  subnet_self_link      = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-prod-net-spoke-usc1-snet"
  secrets_kms_key       = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/gke"
  apply_service_account = "bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com"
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

  # La salida se lee del recurso, no de la variable: así las raíces pueden
  # comprobar en sus pruebas lo que de verdad le llega al clúster.
  assert {
    condition     = output.control_plane_access.dns_external_traffic && output.control_plane_access.authorized_cidrs == 0
    error_message = "La salida control_plane_access debe reflejar el endpoint DNS abierto y 0 redes en el endpoint por IP."
  }
}

run "salida_de_acceso_cerrada_por_defecto" {
  command = plan

  assert {
    condition     = output.control_plane_access.dns_external_traffic == false && output.control_plane_access.authorized_cidrs == 0
    error_message = "Por defecto la salida control_plane_access debe mostrar el plano de control cerrado."
  }
}

# Segundo clúster en el mismo proyecto (el de DR): el sufijo cambia el nombre
# del clúster y el de la cuenta de los nodos, para que no choquen con el
# principal.
run "sufijo_para_un_segundo_cluster_en_el_proyecto" {
  command = plan

  variables {
    name_suffix      = "dr"
    region           = "us-east4"
    subnet_self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-east4/subnetworks/bnt-prod-net-spoke-use4-snet"
    secrets_kms_key  = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/gke"
  }

  assert {
    condition     = google_container_cluster.this.name == "bnt-prod-app-gke-dr" && google_container_cluster.this.location == "us-east4"
    error_message = "Con sufijo, el clúster debe llamarse bnt-<env>-app-gke-<sufijo>."
  }

  assert {
    condition     = google_service_account.nodes.account_id == "bnt-prod-gke-nodes-dr"
    error_message = "Con sufijo, la cuenta de los nodos debe ser distinta de la del clúster principal."
  }

  # El segundo clúster es tan cerrado como el primero.
  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_nodes && length(google_container_cluster.this.master_authorized_networks_config[0].cidr_blocks) == 0 && google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].allow_external_traffic == false
    error_message = "El clúster con sufijo debe ser privado: nodos sin IP pública y plano de control cerrado."
  }

  assert {
    condition     = google_container_cluster.this.database_encryption[0].key_name == "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/gke"
    error_message = "El clúster de us-east4 debe cifrar los Secrets con la llave de us-east4."
  }
}

run "falla_con_sufijo_invalido" {
  command = plan

  variables {
    name_suffix = "DR_2"
  }

  expect_failures = [var.name_suffix]
}

# Los Secrets no se pueden cifrar con una llave de otra región: GKE lo rechaza
# al crear el clúster. Aquí falla desde el plan.
run "falla_con_llave_de_otra_region" {
  command = plan

  variables {
    region = "us-east4"
  }

  expect_failures = [google_container_cluster.this]
}

# CIS 1.6 y 1.8: la cuenta de apply recibe Service Account User solo sobre la
# cuenta de los nodos, no sobre todo el proyecto.
run "service_account_user_solo_sobre_la_cuenta_de_los_nodos" {
  command = plan

  assert {
    condition     = google_service_account_iam_member.apply_act_as.role == "roles/iam.serviceAccountUser"
    error_message = "La cuenta de apply debe recibir Service Account User sobre la cuenta de los nodos."
  }

  assert {
    condition     = google_service_account_iam_member.apply_act_as.member == "serviceAccount:${var.apply_service_account}"
    error_message = "Service Account User debe ir a la cuenta de apply recibida."
  }
}

run "falla_con_cuenta_de_apply_mal_escrita" {
  command = plan

  variables {
    apply_service_account = "user:alguien@example.com"
  }

  expect_failures = [var.apply_service_account]
}

run "cifra_discos_de_arranque_con_cmek" {
  command = plan

  variables {
    encrypt_boot_disks = true
  }

  assert {
    condition     = google_container_cluster.this.cluster_autoscaling[0].auto_provisioning_defaults[0].boot_disk_kms_key == var.secrets_kms_key
    error_message = "Autopilot debe usar la llave regional para los discos de arranque cuando se activa CMEK."
  }
}
