# Pruebas del módulo backup-dr. Proveedor simulado: no tocan GCP.
# En plan no se conocen los atributos calculados (id, name, service_account),
# así que solo se afirma sobre lo que el módulo escribe.

mock_provider "google" {}

variables {
  project_id        = "bnt-sandbox-test"
  env               = "prod"
  region            = "us-central1"
  instance_id       = "bnt-prod-app-sql"
  backup_start_hour = 8
  labels = {
    env         = "prod"
    app         = "workloads"
    owner       = "gcp-seguridad-admins"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "boveda_con_retencion_minima_y_acceso_al_proyecto" {
  command = plan

  assert {
    condition     = google_backup_dr_backup_vault.this.backup_minimum_enforced_retention_duration == "86400s"
    error_message = "La retención mínima de la bóveda (1 día por defecto) debe ir en segundos."
  }

  assert {
    condition     = google_backup_dr_backup_vault.this.access_restriction == "WITHIN_PROJECT"
    error_message = "La bóveda debe quedar restringida al proyecto (el sandbox no tiene organización)."
  }

  assert {
    condition     = google_backup_dr_backup_vault.this.location == "us-central1" && google_backup_dr_backup_vault.this.project == var.project_id
    error_message = "La bóveda va en la región y el proyecto indicados."
  }

  assert {
    condition     = google_backup_dr_backup_vault.this.labels["managed_by"] == "terraform"
    error_message = "La bóveda debe llevar las etiquetas obligatorias."
  }
}

run "plan_diario_de_cloud_sql_con_pitr" {
  command = plan

  assert {
    condition     = google_backup_dr_backup_plan.this.resource_type == "sqladmin.googleapis.com/Instance"
    error_message = "El plan debe ser de tipo Cloud SQL."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this.backup_rules[0].standard_schedule[0].recurrence_type == "DAILY"
    error_message = "El respaldo debe ser diario."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this.backup_rules[0].backup_retention_days == 30
    error_message = "La retención por defecto es de 30 días."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this.log_retention_days == 7
    error_message = "El plan gobierna el PITR: 7 días de registros por defecto."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this.backup_rules[0].standard_schedule[0].backup_window[0].start_hour_of_day == 8
    error_message = "La ventana debe empezar a la hora indicada."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this.backup_rules[0].standard_schedule[0].time_zone == "UTC"
    error_message = "El horario se interpreta en UTC."
  }
}

run "asociacion_apunta_a_la_instancia_primaria" {
  command = plan

  assert {
    condition     = google_backup_dr_backup_plan_association.this.resource == "projects/bnt-sandbox-test/instances/bnt-prod-app-sql"
    error_message = "La asociación debe apuntar a projects/<proyecto>/instances/<instancia>."
  }

  assert {
    condition     = google_backup_dr_backup_plan_association.this.resource_type == "sqladmin.googleapis.com/Instance"
    error_message = "La asociación debe ser de tipo Cloud SQL."
  }

  assert {
    condition     = google_backup_dr_backup_plan_association.this.location == "us-central1"
    error_message = "La asociación va en la región de la instancia."
  }
}

run "nombres_siguen_la_convencion" {
  command = plan

  assert {
    condition     = google_backup_dr_backup_vault.this.backup_vault_id == "bnt-prod-backup-vault"
    error_message = "La bóveda se llama bnt-<entorno>-backup-vault."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this.backup_plan_id == "bnt-prod-sql-daily"
    error_message = "El plan se llama bnt-<entorno>-sql-daily."
  }

  assert {
    condition     = google_backup_dr_backup_plan_association.this.backup_plan_association_id == "bnt-prod-sql-primary"
    error_message = "La asociación se llama bnt-<entorno>-sql-primary."
  }
}

run "retencion_minima_de_la_boveda_en_segundos" {
  command = plan

  variables {
    vault_min_retention_days = 7
  }

  assert {
    condition     = google_backup_dr_backup_vault.this.backup_minimum_enforced_retention_duration == "604800s"
    error_message = "7 días son 604800 segundos."
  }
}

run "acepta_us_east4" {
  command = plan

  variables {
    region = "us-east4"
  }

  assert {
    condition     = google_backup_dr_backup_plan.this.location == "us-east4"
    error_message = "us-east4 es una región permitida."
  }
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    region = "us-west1"
  }

  expect_failures = [var.region]
}

run "falla_con_entorno_desconocido" {
  command = plan

  variables {
    env = "staging"
  }

  expect_failures = [var.env]
}

run "falla_con_proyecto_invalido" {
  command = plan

  variables {
    project_id = "X"
  }

  expect_failures = [var.project_id]
}

run "falla_con_instancia_fuera_de_formato" {
  command = plan

  variables {
    instance_id = "projects/bnt-sandbox-test/instances/bnt-prod-app-sql"
  }

  expect_failures = [var.instance_id]
}

run "falla_con_retencion_menor_a_la_de_la_boveda" {
  command = plan

  variables {
    retention_days           = 5
    vault_min_retention_days = 7
    pitr_log_retention_days  = 3
  }

  expect_failures = [var.retention_days]
}

run "falla_con_retencion_de_cero_dias" {
  command = plan

  variables {
    retention_days = 0
  }

  expect_failures = [var.retention_days]
}

run "falla_con_registros_pitr_mayores_a_la_retencion" {
  command = plan

  variables {
    retention_days          = 7
    pitr_log_retention_days = 10
  }

  expect_failures = [var.pitr_log_retention_days]
}

run "falla_con_registros_pitr_de_cero_dias" {
  command = plan

  variables {
    pitr_log_retention_days = 0
  }

  expect_failures = [var.pitr_log_retention_days]
}

run "falla_con_retencion_minima_de_boveda_de_cero_dias" {
  command = plan

  variables {
    vault_min_retention_days = 0
  }

  expect_failures = [var.vault_min_retention_days]
}

run "falla_con_hora_de_inicio_fuera_de_rango" {
  command = plan

  variables {
    backup_start_hour = 24
  }

  expect_failures = [var.backup_start_hour]
}

run "falla_si_faltan_etiquetas_obligatorias" {
  command = plan

  variables {
    labels = {
      env = "prod"
    }
  }

  expect_failures = [var.labels]
}

run "falla_si_managed_by_no_es_terraform" {
  command = plan

  variables {
    labels = {
      env         = "prod"
      app         = "workloads"
      owner       = "gcp-seguridad-admins"
      cost_center = "test"
      managed_by  = "manual"
    }
  }

  expect_failures = [var.labels]
}
