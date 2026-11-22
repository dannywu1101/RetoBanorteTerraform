# Pruebas de 6-observability. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

override_data {
  target = data.terraform_remote_state.security
  values = { outputs = { kms_keys = { common-usc1 = { gcs = "projects/p/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/gcs" } } } }
}

override_data {
  target = data.google_project.this
  values = { number = "123456789012" }
}

# notification_email = null explícito: así la prueba no depende de un
# terraform.tfvars local (terraform test también lo carga).
variables {
  project_id         = "bnt-sandbox-test"
  state_bucket       = "bnt-common-tfstate-test"
  cost_center        = "test"
  notification_email = null
}

run "logs_centralizados_cifrados" {
  command = plan

  assert {
    condition     = module.logs_bucket.name == "bnt-common-logs-123456789012"
    error_message = "El bucket de logs debe seguir la convención."
  }

  assert {
    condition     = strcontains(google_logging_project_sink.central.filter, "cloudaudit.googleapis.com") && strcontains(google_logging_project_sink.central.filter, "vpc_flows")
    error_message = "El sink debe llevar auditoría y flow logs."
  }

  assert {
    condition     = google_logging_project_sink.central.unique_writer_identity
    error_message = "El sink debe tener su propia identidad."
  }
}

run "alertas_del_diseno" {
  command = plan

  assert {
    condition     = toset(keys(google_monitoring_alert_policy.this)) == toset(["sql-cpu", "sql-disco", "sql-atraso-replica", "gke-reinicios"])
    error_message = "Deben existir las 4 alertas del diseño."
  }

  assert {
    condition     = google_monitoring_alert_policy.this["sql-atraso-replica"].conditions[0].condition_threshold[0].threshold_value == 60
    error_message = "La alerta de atraso de la réplica debe dispararse a los 60 s."
  }

  assert {
    condition     = length(google_monitoring_notification_channel.email) == 0
    error_message = "Sin correo no debe crearse canal."
  }
}

run "canal_de_correo" {
  command = plan

  variables {
    notification_email = "equipo@example.com"
  }

  assert {
    condition     = length(google_monitoring_notification_channel.email) == 1
    error_message = "Con correo debe crearse el canal."
  }
}
