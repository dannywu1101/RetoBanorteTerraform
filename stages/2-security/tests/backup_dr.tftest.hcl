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
