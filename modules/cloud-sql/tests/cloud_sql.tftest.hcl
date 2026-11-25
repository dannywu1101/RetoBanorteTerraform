# Pruebas del módulo cloud-sql. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  project_id     = "bnt-sandbox-test"
  env            = "dev"
  network_id     = "projects/bnt-sandbox-test/global/networks/bnt-dev-net-spoke-vpc"
  psa_connection = "servicenetworking-googleapis-com"
  kms_key        = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/sql"
  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "solo_ip_privada_y_cmek" {
  command = plan

  assert {
    condition     = google_sql_database_instance.primary.settings[0].ip_configuration[0].ipv4_enabled == false
    error_message = "La base de datos no debe tener IP pública (regla 3)."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].ip_configuration[0].private_network == var.network_id
    error_message = "La IP privada debe estar en la VPC del entorno."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].ip_configuration[0].ssl_mode == "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    error_message = "Solo se deben aceptar conexiones cifradas."
  }

  assert {
    condition     = google_sql_database_instance.primary.encryption_key_name == var.kms_key
    error_message = "La instancia debe cifrarse con la llave propia (regla 4)."
  }
}

run "respaldos_y_pitr_para_rpo_de_minutos" {
  command = plan

  assert {
    condition     = google_sql_database_instance.primary.settings[0].backup_configuration[0].enabled && google_sql_database_instance.primary.settings[0].backup_configuration[0].point_in_time_recovery_enabled
    error_message = "Debe haber respaldos diarios y recuperación a cualquier minuto (PITR)."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].backup_configuration[0].backup_retention_settings[0].retained_backups == 30
    error_message = "Se deben conservar 30 respaldos (CLAUDE.md §3.6)."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].backup_configuration[0].location == "us-central1"
    error_message = "Los respaldos deben quedarse en una región permitida."
  }
}

run "banderas_cis_y_login_iam" {
  command = plan

  assert {
    condition     = contains([for f in google_sql_database_instance.primary.settings[0].database_flags : "${f.name}=${f.value}"], "cloudsql.iam_authentication=on")
    error_message = "Debe permitirse el login con cuentas de servicio (sin contraseñas)."
  }

  assert {
    condition     = contains([for f in google_sql_database_instance.primary.settings[0].database_flags : "${f.name}=${f.value}"], "cloudsql.enable_pgaudit=on")
    error_message = "pgaudit debe estar activo."
  }
}

run "dev_sin_ha_ni_replica" {
  command = plan

  assert {
    condition     = google_sql_database_instance.primary.settings[0].availability_type == "ZONAL" && length(google_sql_database_instance.dr_replica) == 0
    error_message = "Por defecto (dev) la instancia es zonal y sin réplica."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].edition == "ENTERPRISE"
    error_message = "La edición debe fijarse en ENTERPRISE."
  }
}

run "prod_con_ha_y_replica_en_us_east4" {
  command = plan

  variables {
    env               = "prod"
    tier              = "db-custom-2-7680"
    high_availability = true
    dr_replica = {
      region  = "us-east4"
      kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/sql"
    }
    iam_service_accounts = { app = "bnt-prod-app@bnt-sandbox-test.iam.gserviceaccount.com" }
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].availability_type == "REGIONAL"
    error_message = "Prod debe tener alta disponibilidad regional."
  }

  assert {
    condition     = google_sql_database_instance.dr_replica[0].region == "us-east4" && google_sql_database_instance.dr_replica[0].encryption_key_name == var.dr_replica.kms_key
    error_message = "La réplica de DR debe estar en us-east4 y cifrada con la llave de esa región."
  }

  assert {
    condition     = google_sql_database_instance.dr_replica[0].settings[0].ip_configuration[0].ipv4_enabled == false
    error_message = "La réplica tampoco debe tener IP pública."
  }

  assert {
    condition     = google_sql_user.iam["app"].name == "bnt-prod-app@bnt-sandbox-test.iam" && google_sql_user.iam["app"].type == "CLOUD_IAM_SERVICE_ACCOUNT"
    error_message = "Los usuarios deben ser de tipo IAM, sin contraseña."
  }
}

run "falla_ha_con_maquina_compartida" {
  command = plan

  variables {
    high_availability = true
  }

  expect_failures = [var.high_availability]
}

run "falla_replica_en_la_misma_region" {
  command = plan

  variables {
    dr_replica = {
      region  = "us-central1"
      kms_key = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/sql"
    }
  }

  expect_failures = [var.dr_replica]
}

# GCP no deja reusar el nombre de una instancia borrada durante unos 7 días.
run "nombre_sin_sufijo_por_defecto" {
  command = plan

  assert {
    condition     = google_sql_database_instance.primary.name == "bnt-dev-app-sql"
    error_message = "Sin sufijo el nombre sigue la convención de siempre."
  }
}

run "sufijo_cambia_el_nombre_de_la_instancia_y_de_la_replica" {
  command = plan

  variables {
    env               = "prod"
    name_suffix       = "b"
    tier              = "db-custom-2-7680"
    high_availability = true
    dr_replica = {
      region  = "us-east4"
      kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/sql"
    }
  }

  assert {
    condition     = google_sql_database_instance.primary.name == "bnt-prod-app-sql-b"
    error_message = "El sufijo debe agregarse al nombre de la instancia."
  }

  assert {
    condition     = google_sql_database_instance.dr_replica[0].name == "bnt-prod-app-sql-b-dr"
    error_message = "La réplica debe heredar el sufijo."
  }
}

run "falla_con_sufijo_invalido" {
  command = plan

  variables {
    name_suffix = "Mal_Sufijo"
  }

  expect_failures = [var.name_suffix]
}

# Interruptor de los respaldos nativos (ADR 0023): Backup and DR los reemplaza y
# una instancia no puede usar los dos. Por defecto siguen encendidos (dev no cambia).
run "respaldos_nativos_encendidos_por_defecto" {
  command = plan

  assert {
    condition     = var.native_backups_enabled == true && output.native_backups_enabled == true
    error_message = "Por defecto la instancia debe seguir con sus respaldos nativos."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].backup_configuration[0].point_in_time_recovery_enabled == true
    error_message = "Por defecto el PITR nativo debe seguir encendido."
  }
}

run "apaga_respaldos_nativos_y_pitr_para_backup_and_dr" {
  command = plan

  variables {
    env                    = "prod"
    tier                   = "db-custom-2-7680"
    high_availability      = true
    native_backups_enabled = false
    dr_replica = {
      region  = "us-east4"
      kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/sql"
    }
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].backup_configuration[0].enabled == false
    error_message = "Con native_backups_enabled = false no debe haber respaldos nativos (los hace Backup and DR)."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].backup_configuration[0].point_in_time_recovery_enabled == false
    error_message = "Con native_backups_enabled = false el PITR nativo debe apagarse (lo gobierna el plan de Backup and DR)."
  }

  assert {
    condition     = output.native_backups_enabled == false
    error_message = "La salida native_backups_enabled debe reflejar el bloque de respaldo de la instancia."
  }

  # La alta disponibilidad y la réplica no dependen del interruptor.
  assert {
    condition     = google_sql_database_instance.primary.settings[0].availability_type == "REGIONAL" && length(google_sql_database_instance.dr_replica) == 1
    error_message = "Apagar los respaldos nativos no debe quitar la alta disponibilidad ni la réplica de DR."
  }

  # La réplica nunca lleva bloque de respaldo: Cloud SQL no respalda réplicas.
  assert {
    condition     = length(google_sql_database_instance.dr_replica[0].settings[0].backup_configuration) == 0
    error_message = "La réplica no debe declarar respaldos."
  }
}
