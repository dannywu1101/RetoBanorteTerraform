# Pruebas del módulo storage. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  project_id = "bnt-sandbox-test"
  name       = "bnt-dev-app-data-123456789012"
  kms_key    = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gcs"
  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "bucket_seguro" {
  command = plan

  assert {
    condition     = google_storage_bucket.this.encryption[0].default_kms_key_name == var.kms_key
    error_message = "El bucket debe cifrarse con la llave propia (regla 4)."
  }

  assert {
    condition     = google_storage_bucket.this.public_access_prevention == "enforced" && google_storage_bucket.this.uniform_bucket_level_access
    error_message = "El bucket no debe poder hacerse público."
  }

  assert {
    condition     = google_storage_bucket.this.versioning[0].enabled
    error_message = "El bucket debe tener versionado."
  }

  assert {
    condition     = google_storage_bucket.this.location == "US-CENTRAL1" && google_storage_bucket.this.force_destroy == false
    error_message = "Por defecto el bucket queda en us-central1 y no se puede borrar con objetos."
  }
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    location = "US"
  }

  expect_failures = [var.location]
}

run "falla_con_nombre_fuera_de_convencion" {
  command = plan

  variables {
    name = "mi-bucket"
  }

  expect_failures = [var.name]
}
