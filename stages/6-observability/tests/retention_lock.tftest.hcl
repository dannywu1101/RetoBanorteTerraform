# Pruebas del interruptor log_retention_locked (control CIS 2.3: retención con
# Bucket Lock en el bucket que recibe los logs). Proveedor simulado: no tocan GCP.
#
# El candado es IRREVERSIBLE, así que lo más importante que se prueba aquí es
# que, apagado (valor por defecto), el bucket queda exactamente como hoy.

mock_provider "google" {}

override_data {
  target = data.terraform_remote_state.security
  values = { outputs = { kms_keys = { common-usc1 = { gcs = "projects/p/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/gcs" } } } }
}

override_data {
  target = data.google_project.this
  values = { number = "123456789012" }
}

variables {
  project_id         = "bnt-sandbox-test"
  state_bucket       = "bnt-common-tfstate-test"
  cost_center        = "test"
  notification_email = null
}

run "apagado_por_defecto_sin_politica" {
  command = plan

  assert {
    condition     = var.log_retention_locked == false
    error_message = "El interruptor debe venir apagado: el candado es irreversible."
  }

  assert {
    condition     = length(module.logs_bucket.retention_policy) == 0
    error_message = "Apagado, el bucket de logs no debe llevar política de retención."
  }
}

run "encendido_politica_con_candado" {
  command = plan

  variables {
    log_retention_locked = true
  }

  assert {
    condition     = length(module.logs_bucket.retention_policy) == 1
    error_message = "Encendido, el bucket de logs debe llevar política de retención."
  }

  assert {
    condition     = module.logs_bucket.retention_policy[0].is_locked
    error_message = "Encendido, la política debe llevar candado (Bucket Lock)."
  }

  assert {
    condition     = module.logs_bucket.retention_policy[0].retention_period == 30 * 86400
    error_message = "El periodo debe ser log_retention_days (30 por defecto) en segundos."
  }
}

run "encendido_sigue_a_log_retention_days" {
  command = plan

  variables {
    log_retention_locked = true
    log_retention_days   = 90
  }

  assert {
    condition     = module.logs_bucket.retention_policy[0].retention_period == 90 * 86400
    error_message = "El candado debe durar lo mismo que log_retention_days."
  }
}
