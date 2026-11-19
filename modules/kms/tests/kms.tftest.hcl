# Pruebas del módulo kms. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  project_id   = "bnt-sandbox-test"
  keyring_name = "bnt-prod-sec-usc1-kr"
  location     = "us-central1"
  keys = {
    sql     = { cloud_sql = "serviceAccount:sql-agent@example.iam.gserviceaccount.com" }
    gke     = { gke = "serviceAccount:gke-agent@example.iam.gserviceaccount.com", compute = "serviceAccount:compute-agent@example.iam.gserviceaccount.com" }
    secrets = {}
  }
  labels = {
    env         = "prod"
    app         = "security"
    owner       = "gcp-seguridad-admins"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "keyring_y_llaves" {
  command = plan

  assert {
    condition     = google_kms_key_ring.this.name == "bnt-prod-sec-usc1-kr" && google_kms_key_ring.this.location == "us-central1"
    error_message = "El keyring debe tener el nombre y la región pedidos."
  }

  assert {
    condition     = toset(keys(google_kms_crypto_key.this)) == toset(["sql", "gke", "secrets"])
    error_message = "Debe crearse una llave por cada entrada de keys."
  }

  assert {
    condition     = alltrue([for k in google_kms_crypto_key.this : k.rotation_period == "7776000s" && k.purpose == "ENCRYPT_DECRYPT"])
    error_message = "Todas las llaves deben rotar cada 90 días."
  }

  assert {
    condition     = alltrue([for k in google_kms_crypto_key.this : k.labels["managed_by"] == "terraform"])
    error_message = "Las llaves deben llevar las etiquetas obligatorias."
  }
}

run "permisos_solo_a_los_agentes_de_cada_llave" {
  command = plan

  assert {
    condition     = length(google_kms_crypto_key_iam_member.encrypter_decrypter) == 3
    error_message = "Debe haber un permiso por cada par llave-miembro (1 + 2 + 0)."
  }

  assert {
    condition     = google_kms_crypto_key_iam_member.encrypter_decrypter["gke/compute"].role == "roles/cloudkms.cryptoKeyEncrypterDecrypter"
    error_message = "Los agentes solo deben poder cifrar y descifrar, no administrar la llave."
  }
}

run "falla_con_rotacion_mayor_a_90_dias" {
  command = plan

  variables {
    rotation_period = "31536000s"
  }

  expect_failures = [var.rotation_period]
}

run "falla_con_permiso_a_una_persona" {
  command = plan

  variables {
    keys = { sql = { persona = "user:alguien@example.com" } }
  }

  expect_failures = [var.keys]
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    location = "europe-west1"
  }

  expect_failures = [var.location]
}
