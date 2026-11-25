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

# --- Política de retención (control CIS 2.3) ---

run "sin_politica_de_retencion_por_defecto" {
  command = plan

  assert {
    condition     = length(google_storage_bucket.this.retention_policy) == 0
    error_message = "Por defecto el bucket no debe llevar política de retención."
  }
}

run "retencion_sin_candado" {
  command = plan

  variables {
    retention_policy = { days = 30 }
  }

  assert {
    condition     = length(google_storage_bucket.this.retention_policy) == 1
    error_message = "Con periodo debe crearse la política de retención."
  }

  assert {
    condition     = google_storage_bucket.this.retention_policy[0].retention_period == 30 * 86400
    error_message = "El periodo debe ir en segundos: 30 días son 2 592 000 s."
  }

  assert {
    condition     = google_storage_bucket.this.retention_policy[0].is_locked == false
    error_message = "Sin pedirlo, la política no debe llevar candado."
  }
}

run "retencion_con_candado" {
  command = plan

  variables {
    retention_days   = 30
    retention_policy = { days = 30, is_locked = true }
  }

  assert {
    condition     = google_storage_bucket.this.retention_policy[0].is_locked
    error_message = "Con is_locked la política debe llevar candado (Bucket Lock)."
  }

  assert {
    condition     = google_storage_bucket.this.retention_policy[0].retention_period == 2592000
    error_message = "El candado debe cubrir los 30 días pedidos."
  }
}

run "falla_candado_sin_periodo" {
  command = plan

  variables {
    retention_policy = { is_locked = true }
  }

  expect_failures = [var.retention_policy]
}

run "falla_periodo_menor_a_un_dia" {
  command = plan

  variables {
    retention_policy = { days = 0 }
  }

  expect_failures = [var.retention_policy]
}

# Un objeto bajo retención no se puede borrar: si la retención dura más que la
# edad de borrado, retention_days dejaría de decir la verdad.
run "falla_retencion_mayor_que_el_borrado" {
  command = plan

  variables {
    retention_days   = 30
    retention_policy = { days = 90 }
  }

  expect_failures = [var.retention_policy]
}

run "retencion_menor_que_el_borrado" {
  command = plan

  variables {
    retention_days   = 90
    retention_policy = { days = 30 }
  }

  assert {
    condition     = google_storage_bucket.this.retention_policy[0].retention_period == 2592000
    error_message = "Una retención más corta que la edad de borrado es coherente."
  }
}
