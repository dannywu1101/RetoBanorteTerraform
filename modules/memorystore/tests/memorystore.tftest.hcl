# Pruebas del módulo memorystore. Proveedor simulado: no tocan GCP.
# Solo se afirma sobre lo que el módulo escribe; host, puerto e ID son
# calculados y el simulado no los conoce.

mock_provider "google" {}

variables {
  project_id     = "bnt-sandbox-test"
  env            = "dev"
  network_id     = "projects/bnt-sandbox-test/global/networks/bnt-dev-net-spoke-vpc"
  psa_connection = "servicenetworking-googleapis-com"
  kms_key        = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/redis"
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
    condition     = google_redis_instance.this.connect_mode == "PRIVATE_SERVICE_ACCESS"
    error_message = "Redis debe conectarse por Private Service Access (solo IP privada)."
  }

  assert {
    condition     = google_redis_instance.this.authorized_network == var.network_id
    error_message = "La instancia debe estar en la VPC del entorno."
  }

  assert {
    condition     = google_redis_instance.this.customer_managed_key == var.kms_key
    error_message = "La instancia debe cifrarse con la llave propia (regla 4)."
  }

  assert {
    condition     = google_redis_instance.this.transit_encryption_mode == "SERVER_AUTHENTICATION"
    error_message = "El tráfico debe ir cifrado con TLS."
  }

  assert {
    condition     = google_redis_instance.this.auth_enabled == true
    error_message = "AUTH debe estar activo por defecto."
  }
}

run "valores_baratos_para_dev" {
  command = plan

  assert {
    condition     = google_redis_instance.this.name == "bnt-dev-app-redis"
    error_message = "El nombre debe seguir la convención bnt-<entorno>-app-redis."
  }

  assert {
    condition     = google_redis_instance.this.tier == "BASIC"
    error_message = "Por defecto la instancia es BASIC (sin HA)."
  }

  assert {
    condition     = google_redis_instance.this.memory_size_gb == 1
    error_message = "Por defecto la instancia es de 1 GB."
  }

  assert {
    condition     = google_redis_instance.this.region == "us-central1"
    error_message = "La región por defecto es us-central1."
  }
}

run "alta_disponibilidad_usa_standard_ha" {
  command = plan

  variables {
    high_availability = true
    memory_size_gb    = 5
  }

  assert {
    condition     = google_redis_instance.this.tier == "STANDARD_HA"
    error_message = "high_availability debe usar el nivel STANDARD_HA."
  }

  assert {
    condition     = google_redis_instance.this.memory_size_gb == 5
    error_message = "El tamaño de memoria debe respetarse."
  }
}

run "nombre_con_sufijo" {
  command = plan

  variables {
    env         = "prod"
    name_suffix = "b"
  }

  assert {
    condition     = google_redis_instance.this.name == "bnt-prod-app-redis-b"
    error_message = "El sufijo debe agregarse al nombre."
  }
}

run "region_us_east4_con_llave_de_la_misma_region" {
  command = plan

  variables {
    region  = "us-east4"
    kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/redis"
  }

  assert {
    condition     = google_redis_instance.this.region == "us-east4"
    error_message = "us-east4 es una región permitida."
  }
}

run "etiquetas_y_ventana_de_mantenimiento" {
  command = plan

  assert {
    condition     = google_redis_instance.this.labels == var.labels
    error_message = "Las etiquetas obligatorias deben aplicarse a la instancia."
  }

  assert {
    condition     = google_redis_instance.this.maintenance_policy[0].weekly_maintenance_window[0].day == "SUNDAY"
    error_message = "El mantenimiento por defecto es en domingo."
  }

  assert {
    condition     = google_redis_instance.this.maintenance_policy[0].weekly_maintenance_window[0].start_time[0].hours == 9
    error_message = "El mantenimiento por defecto empieza a las 09:00 UTC (03:00 en Ciudad de México)."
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
    env = "stage"
  }

  expect_failures = [var.env]
}

run "falla_con_sufijo_invalido" {
  command = plan

  variables {
    name_suffix = "con-guion"
  }

  expect_failures = [var.name_suffix]
}

run "falla_con_red_invalida" {
  command = plan

  variables {
    network_id = "bnt-dev-net-spoke-vpc"
  }

  expect_failures = [var.network_id]
}

run "falla_sin_conexion_psa" {
  command = plan

  variables {
    psa_connection = ""
  }

  expect_failures = [var.psa_connection]
}

run "falla_con_llave_kms_incompleta" {
  command = plan

  variables {
    kms_key = "redis"
  }

  expect_failures = [var.kms_key]
}

run "falla_con_llave_de_otra_region" {
  command = plan

  variables {
    kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/redis"
  }

  expect_failures = [var.kms_key]
}

run "falla_con_memoria_cero" {
  command = plan

  variables {
    memory_size_gb = 0
  }

  expect_failures = [var.memory_size_gb]
}

run "falla_con_version_de_redis_invalida" {
  command = plan

  variables {
    redis_version = "7.2"
  }

  expect_failures = [var.redis_version]
}

run "falla_con_dia_de_mantenimiento_invalido" {
  command = plan

  variables {
    maintenance_window = { day = "DOMINGO", hour = 9 }
  }

  expect_failures = [var.maintenance_window]
}

run "falla_con_hora_de_mantenimiento_invalida" {
  command = plan

  variables {
    maintenance_window = { day = "SUNDAY", hour = 24 }
  }

  expect_failures = [var.maintenance_window]
}

run "falla_sin_etiqueta_obligatoria" {
  command = plan

  variables {
    labels = {
      env        = "dev"
      managed_by = "terraform"
    }
  }

  expect_failures = [var.labels]
}

run "falla_con_managed_by_distinto_de_terraform" {
  command = plan

  variables {
    labels = {
      env         = "dev"
      app         = "workloads"
      owner       = "gcp-desarrolladores"
      cost_center = "test"
      managed_by  = "manual"
    }
  }

  expect_failures = [var.labels]
}

# --- Copia de la contraseña a Secret Manager (ADR 0017, sección "Contraseña
# para la aplicación") ---

run "sin_llave_de_secretos_no_crea_el_secreto" {
  command = plan

  assert {
    condition     = length(google_secret_manager_secret.auth) == 0 && length(google_secret_manager_secret_version.auth) == 0 && length(google_secret_manager_secret_iam_member.auth_accessor) == 0
    error_message = "Sin auth_secret_kms_key no debe crearse el secreto, su versión ni permisos."
  }

  assert {
    condition     = output.auth_secret_id == null
    error_message = "Sin secreto, la salida auth_secret_id debe ser null."
  }
}

run "con_llave_crea_el_secreto_con_cmek_en_la_region" {
  command = plan

  variables {
    auth_secret_kms_key   = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/secrets"
    auth_secret_accessors = { app = "serviceAccount:bnt-dev-app@bnt-sandbox-test.iam.gserviceaccount.com" }
  }

  assert {
    condition     = google_secret_manager_secret.auth[0].secret_id == "bnt-dev-app-redis-auth"
    error_message = "El secreto debe llamarse bnt-<entorno>-app-redis[-sufijo]-auth."
  }

  # Una sola réplica, en la región de la instancia y cifrada con la llave
  # propia (reglas 4 y 5).
  assert {
    condition     = length(google_secret_manager_secret.auth[0].replication[0].user_managed[0].replicas) == 1
    error_message = "El secreto debe tener una sola réplica."
  }

  assert {
    condition     = one(google_secret_manager_secret.auth[0].replication[0].user_managed[0].replicas[*].location) == "us-central1"
    error_message = "La réplica del secreto debe estar en la región de la instancia."
  }

  assert {
    condition     = one(google_secret_manager_secret.auth[0].replication[0].user_managed[0].replicas[*].customer_managed_encryption[0].kms_key_name) == var.auth_secret_kms_key
    error_message = "El secreto debe cifrarse con la llave secrets del entorno (CMEK)."
  }

  assert {
    condition     = google_secret_manager_secret.auth[0].labels == var.labels
    error_message = "El secreto debe llevar las etiquetas obligatorias."
  }

  # La versión copia auth_string por un argumento de solo escritura: el valor
  # no se puede leer en el plan, así que se comprueba que exista, que use
  # secret_data_wo y que no use secret_data (que dejaría otra copia en el
  # estado y obligaría a la cuenta de plan a leer el valor en cada refresco).
  assert {
    condition     = length(google_secret_manager_secret_version.auth) == 1 && google_secret_manager_secret_version.auth[0].secret_data_wo_version == 1 && google_secret_manager_secret_version.auth[0].secret_data == null
    error_message = "Debe crearse una versión con la contraseña por secret_data_wo, sin secret_data."
  }

  assert {
    condition     = output.auth_secret_id == "bnt-dev-app-redis-auth"
    error_message = "La salida auth_secret_id debe dar el nombre del secreto (nunca su valor)."
  }

  # Solo la cuenta indicada puede leer el valor, y solo de este secreto.
  assert {
    condition     = toset([for m in google_secret_manager_secret_iam_member.auth_accessor : m.member]) == toset(["serviceAccount:bnt-dev-app@bnt-sandbox-test.iam.gserviceaccount.com"])
    error_message = "Solo las cuentas de auth_secret_accessors deben poder leer el secreto."
  }

  assert {
    condition     = alltrue([for m in google_secret_manager_secret_iam_member.auth_accessor : m.role == "roles/secretmanager.secretAccessor"])
    error_message = "El permiso debe ser roles/secretmanager.secretAccessor, nada más."
  }
}

run "secreto_con_sufijo_y_en_us_east4" {
  command = plan

  variables {
    env                 = "prod"
    name_suffix         = "b"
    region              = "us-east4"
    kms_key             = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/redis"
    auth_secret_kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/secrets"
  }

  assert {
    condition     = google_secret_manager_secret.auth[0].secret_id == "bnt-prod-app-redis-b-auth" && one(google_secret_manager_secret.auth[0].replication[0].user_managed[0].replicas[*].location) == "us-east4"
    error_message = "El secreto debe seguir el nombre y la región de la instancia."
  }

  assert {
    condition     = length(google_secret_manager_secret_iam_member.auth_accessor) == 0
    error_message = "Sin auth_secret_accessors nadie recibe permiso de lectura."
  }
}

run "falla_con_llave_de_secretos_de_otra_region" {
  command = plan

  variables {
    auth_secret_kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/secrets"
  }

  expect_failures = [var.auth_secret_kms_key]
}

run "falla_con_llave_de_secretos_incompleta" {
  command = plan

  variables {
    auth_secret_kms_key = "secrets"
  }

  expect_failures = [var.auth_secret_kms_key]
}

run "falla_si_se_pide_secreto_sin_auth" {
  command = plan

  variables {
    auth_enabled        = false
    auth_secret_kms_key = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/secrets"
  }

  expect_failures = [var.auth_secret_kms_key]
}

run "falla_con_lector_que_no_es_cuenta_de_servicio" {
  command = plan

  variables {
    auth_secret_kms_key   = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/secrets"
    auth_secret_accessors = { persona = "user:alguien@example.com" }
  }

  expect_failures = [var.auth_secret_accessors]
}
