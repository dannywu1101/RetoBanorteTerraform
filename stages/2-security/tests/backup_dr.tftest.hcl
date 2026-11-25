# Pruebas de la API de Backup and DR en 2-security. Proveedores simulados: no
# tocan GCP. Archivo aparte para no chocar con security.tftest.hcl.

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

run "habilita_la_api_de_backup_and_dr" {
  command = plan

  assert {
    condition     = contains(keys(google_project_service.this), "backupdr.googleapis.com")
    error_message = "2-security debe habilitar backupdr.googleapis.com (módulo backup-dr)."
  }
}

# La instancia de prod usa CMEK: el agente de servicio de Backup and DR del
# proyecto necesita cryptoKeyEncrypterDecrypter sobre la llave sql de la
# instancia, o la asociación falla. Solo en prod-usc1 (mínimo privilegio).
run "agente_de_backup_and_dr_solo_en_la_llave_sql_de_prod_usc1" {
  command = plan

  assert {
    condition     = local.agents.backup_dr == "serviceAccount:service-123456789012@gcp-sa-backupdr.iam.gserviceaccount.com"
    error_message = "El agente de Backup and DR debe tener el formato service-<número>@gcp-sa-backupdr.iam.gserviceaccount.com."
  }

  assert {
    condition     = google_project_service_identity.backup_dr.service == "backupdr.googleapis.com"
    error_message = "Hay que crear el agente de Backup and DR antes de darle permiso sobre la llave."
  }

  assert {
    condition     = local.keyrings["prod-usc1"].keys.sql == { cloud_sql = local.agents.cloud_sql, backup_dr = local.agents.backup_dr }
    error_message = "La llave sql de prod-usc1 debe tener al agente de Cloud SQL y al de Backup and DR."
  }

  assert {
    condition     = alltrue([for k in ["dev-usc1", "qa-usc1", "prod-use4"] : !contains(keys(local.keyrings[k].keys.sql), "backup_dr")])
    error_message = "El agente de Backup and DR no debe tener permiso en las llaves sql de dev, qa ni prod-use4."
  }

  assert {
    condition     = alltrue([for k, v in local.keyrings["prod-usc1"].keys : k == "sql" || !contains(keys(v), "backup_dr")])
    error_message = "El agente de Backup and DR solo debe tener permiso en la llave sql, no en las demás de prod-usc1."
  }

  # El resto de prod-usc1 no cambia.
  assert {
    condition     = toset(keys(local.keyrings["prod-usc1"].keys)) == toset(keys(local.data_keys))
    error_message = "prod-usc1 debe seguir con las mismas llaves."
  }
}
