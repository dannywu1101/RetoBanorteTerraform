# Pruebas de 2-security. Proveedores simulados: no tocan GCP.

mock_provider "google" {}
mock_provider "google-beta" {}

override_data {
  target = data.google_project.this
  values = { number = "123456789012" }
}

override_data {
  target = data.google_storage_project_service_account.this
  values = { email_address = "service-123456789012@gs-project-accounts.iam.gserviceaccount.com" }
}

override_data {
  target = module.binary_authorization.data.google_kms_crypto_key_version.signer
  values = {
    id         = "//cloudkms.googleapis.com/v1/projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/image-signing/cryptoKeyVersions/1"
    public_key = [{ pem = "-----BEGIN PUBLIC KEY-----\nprueba\n-----END PUBLIC KEY-----\n", algorithm = "EC_SIGN_P256_SHA256" }]
  }
}

variables {
  project_id  = "bnt-sandbox-test"
  cost_center = "test"
}

run "un_keyring_por_entorno_y_region" {
  command = plan

  assert {
    condition     = toset(keys(module.kms)) == toset(["dev-usc1", "qa-usc1", "prod-usc1", "prod-use4", "common-usc1", "common-use4"])
    error_message = "Debe haber keyrings para dev, qa, prod (con DR en us-east4) y common."
  }

  assert {
    condition     = alltrue([for k in ["qa-usc1", "prod-usc1", "prod-use4"] : toset(keys(module.kms[k].key_ids)) == toset(["sql", "gcs", "gke", "secrets", "redis", "run"])])
    error_message = "Cada entorno debe tener llaves para Cloud SQL, Storage, GKE y Secret Manager."
  }

  assert {
    condition     = toset(keys(module.kms["common-usc1"].key_ids)) == toset(["secrets", "gcs", "ar"]) && toset(keys(module.kms["common-use4"].key_ids)) == toset(["secrets"])
    error_message = "common debe tener la llave del secreto de la VPN (y en usc1 la del bucket de logs y la del repositorio de imágenes)."
  }

  assert {
    condition     = sum([for m in module.kms : length(m.key_ids)]) == 29
    error_message = "Se esperan 29 llaves, incluida la de Filestore de dev."
  }
}

run "prod_tiene_llaves_en_la_region_de_dr" {
  command = plan

  assert {
    condition     = local.keyrings["prod-use4"].location == "us-east4"
    error_message = "La réplica de DR de prod necesita llaves en us-east4."
  }
}

run "agentes_de_google_correctos" {
  command = plan

  assert {
    condition     = local.agents.cloud_sql == "serviceAccount:service-123456789012@gcp-sa-cloud-sql.iam.gserviceaccount.com"
    error_message = "El agente de Cloud SQL no tiene el formato esperado."
  }

  assert {
    condition     = local.agents.gke == "serviceAccount:service-123456789012@container-engine-robot.iam.gserviceaccount.com"
    error_message = "El agente de GKE no tiene el formato esperado."
  }

  assert {
    condition     = local.agents.compute == "serviceAccount:service-123456789012@compute-system.iam.gserviceaccount.com"
    error_message = "Los discos de GKE se cifran con el agente de Compute Engine."
  }

  assert {
    condition     = local.data_keys.gke == { gke = local.agents.gke, compute = local.agents.compute }
    error_message = "La llave de GKE debe darse al agente de GKE y al de Compute."
  }
}

run "secreto_de_la_vpn_cifrado_y_replicado" {
  command = plan

  assert {
    condition     = google_secret_manager_secret.vpn_psk.secret_id == "bnt-common-vpn-psk"
    error_message = "El secreto de la VPN debe llamarse bnt-common-vpn-psk."
  }

  assert {
    condition     = toset([for r in google_secret_manager_secret.vpn_psk.replication[0].user_managed[0].replicas : r.location]) == toset(["us-central1", "us-east4"])
    error_message = "El secreto solo debe replicarse en us-central1 y us-east4."
  }

  assert {
    condition     = alltrue([for r in google_secret_manager_secret.vpn_psk.replication[0].user_managed[0].replicas : length(r.customer_managed_encryption) == 1])
    error_message = "Cada réplica del secreto debe cifrarse con CMEK."
  }

  assert {
    condition     = google_secret_manager_secret.vpn_psk.labels["managed_by"] == "terraform"
    error_message = "El secreto debe llevar las etiquetas obligatorias."
  }
}

run "binary_authorization_dev_en_auditoria_y_el_resto_bloquea" {
  command = plan

  assert {
    condition     = local.binauthz_cluster_rules == { "us-central1.bnt-dev-app-gke" = "DRYRUN" }
    error_message = "Solo el clúster de dev puede estar en modo auditoría; qa y prod usan la regla por defecto (bloquear)."
  }

  assert {
    condition     = module.binary_authorization.trusted_key_versions == tolist([1])
    error_message = "Fuera de una rotación el attestor debe aceptar una sola versión de la llave."
  }

  assert {
    condition     = module.binary_authorization.attestor_name == "bnt-common-build-attestor"
    error_message = "Debe existir el attestor que verifica las firmas."
  }

  assert {
    condition     = contains(keys(google_project_service.this), "binaryauthorization.googleapis.com") && contains(keys(google_project_service.this), "containeranalysis.googleapis.com")
    error_message = "Deben habilitarse las APIs de Binary Authorization y Container Analysis."
  }
}

run "repositorio_de_imagenes_y_cuenta_de_build" {
  command = plan

  assert {
    condition     = module.images.url == "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-images"
    error_message = "Debe existir el repositorio común de imágenes."
  }

  assert {
    condition     = local.agents.artifact_registry == "serviceAccount:service-123456789012@gcp-sa-artifactregistry.iam.gserviceaccount.com"
    error_message = "El agente de Artifact Registry no tiene el formato esperado."
  }

  assert {
    condition     = local.build_sa == "serviceAccount:bnt-common-build@bnt-sandbox-test.iam.gserviceaccount.com"
    error_message = "La cuenta de build debe ser la que crea 0-bootstrap."
  }

  assert {
    condition     = local.image_signers["build"] == local.build_sa
    error_message = "La cuenta de build debe poder firmar las imágenes."
  }

  assert {
    condition     = contains(keys(google_project_service.this), "artifactregistry.googleapis.com")
    error_message = "Debe habilitarse la API de Artifact Registry."
  }
}

run "repositorio_de_paquetes_para_gitops" {
  command = plan

  assert {
    condition     = module.config_packages.url == "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-config"
    error_message = "Debe existir el repositorio de paquetes de manifiestos."
  }

  assert {
    condition     = contains(keys(google_project_service.this), "gkehub.googleapis.com") && contains(keys(google_project_service.this), "anthosconfigmanagement.googleapis.com")
    error_message = "Deben habilitarse las APIs de fleet y de Config Sync."
  }
}

run "api_de_asset_inventory_habilitada" {
  command = plan

  assert {
    condition     = contains(keys(google_project_service.this), "cloudasset.googleapis.com")
    error_message = "Hace falta la API de Cloud Asset Inventory para verificar que no hay recursos creados a mano."
  }
}

run "cuentas_por_defecto_deshabilitadas" {
  command = plan

  assert {
    condition     = google_project_default_service_accounts.this.action == "DISABLE"
    error_message = "Las cuentas de servicio por defecto deben quedar deshabilitadas: nada debe usarlas."
  }

  assert {
    condition     = google_project_default_service_accounts.this.restore_policy == "REVERT"
    error_message = "Quitar el recurso debe volver a habilitarlas, para poder deshacer el cambio."
  }
}

run "llaves_y_apis_de_memorystore_y_cloud_run" {
  command = plan

  assert {
    condition     = contains(keys(google_project_service.this), "redis.googleapis.com") && contains(keys(google_project_service.this), "run.googleapis.com")
    error_message = "Deben habilitarse las APIs de Memorystore y Cloud Run."
  }

  assert {
    condition     = alltrue([for k in ["dev-usc1", "qa-usc1", "prod-usc1", "prod-use4"] : contains(keys(module.kms[k].key_ids), "redis") && contains(keys(module.kms[k].key_ids), "run")])
    error_message = "Cada keyring de entorno debe tener las llaves redis y run."
  }

  assert {
    condition     = !contains(keys(module.kms["common-usc1"].key_ids), "redis") && !contains(keys(module.kms["common-use4"].key_ids), "run")
    error_message = "Los keyrings common no llevan llaves de Memorystore ni de Cloud Run."
  }
}

# Control CIS 4.4: OS Login para todo el proyecto, no solo en cada instancia.
run "os_login_a_nivel_de_proyecto" {
  command = plan

  assert {
    condition     = google_compute_project_metadata_item.os_login.key == "enable-oslogin"
    error_message = "El metadato de proyecto debe ser enable-oslogin."
  }

  assert {
    condition     = google_compute_project_metadata_item.os_login.value == "TRUE"
    error_message = "OS Login debe quedar activo (TRUE) a nivel de proyecto."
  }

  assert {
    condition     = google_compute_project_metadata_item.os_login.project == "bnt-sandbox-test"
    error_message = "El metadato debe ponerse en el proyecto de la etapa."
  }
}

run "filestore_usa_llave_exclusiva_de_dev" {
  command = plan

  assert {
    condition     = google_project_service.this["file.googleapis.com"].service == google_project_service_identity.filestore.service
    error_message = "El agente de Filestore requiere la API file.googleapis.com."
  }

  assert {
    condition     = local.keyrings["dev-usc1"].keys.filestore.filestore == "serviceAccount:service-123456789012@cloud-filer.iam.gserviceaccount.com"
    error_message = "Solo el agente de Filestore debe usar la llave de dev."
  }
}
