# Pruebas del módulo cloud-run. Proveedor simulado: no tocan GCP.
# En plan no se afirma sobre atributos calculados (p. ej. el correo de la
# cuenta de servicio); solo sobre lo que el módulo fija.

mock_provider "google" {}

variables {
  project_id            = "bnt-sandbox-test"
  env                   = "dev"
  name                  = "demo"
  image                 = "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-images/demo@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  kms_key               = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/run"
  network_id            = "projects/bnt-sandbox-test/global/networks/bnt-dev-vpc"
  subnet_id             = "projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-usc1"
  apply_service_account = "bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com"
  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "servicio_interno_por_defecto" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.ingress == "INGRESS_TRAFFIC_INTERNAL_ONLY"
    error_message = "Por defecto el ingreso debe ser solo interno."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.invoker_iam_disabled == false
    error_message = "La comprobación de invocador de IAM nunca debe apagarse."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.name == "bnt-dev-run-demo" && google_cloud_run_v2_service.this.location == "us-central1"
    error_message = "El nombre sigue bnt-<entorno>-run-<nombre> y la región por defecto es us-central1."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.deletion_protection == true
    error_message = "Por defecto el servicio tiene protección contra borrado."
  }
}

run "exige_binary_authorization" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.binary_authorization[0].use_default == true
    error_message = "El servicio debe aplicar la política de Binary Authorization del proyecto."
  }
}

run "cifra_con_llave_propia" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].encryption_key == var.kms_key
    error_message = "La imagen debe cifrarse con la llave propia (regla 4)."
  }
}

run "sale_por_la_subred_del_entorno" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].vpc_access[0].egress == "ALL_TRAFFIC"
    error_message = "Por defecto todo el tráfico de salida va por la red del entorno."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].vpc_access[0].network_interfaces[0].subnetwork == var.subnet_id && google_cloud_run_v2_service.this.template[0].vpc_access[0].network_interfaces[0].network == var.network_id
    error_message = "Direct VPC egress debe usar la red y la subred del entorno."
  }
}

run "escala_a_cero_por_defecto" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].scaling[0].min_instance_count == 0 && google_cloud_run_v2_service.this.template[0].scaling[0].max_instance_count == 2
    error_message = "Por defecto escala de 0 a 2 instancias."
  }
}

run "cuenta_propia_con_roles_minimos" {
  command = plan

  assert {
    condition     = google_service_account.this.account_id == "bnt-dev-run-demo"
    error_message = "La cuenta de servicio sigue bnt-<entorno>-run-<nombre>."
  }

  assert {
    condition     = length(google_project_iam_member.sa) == 3
    error_message = "La cuenta recibe solo los tres roles base."
  }
}

run "sin_invocadores_por_defecto" {
  command = plan

  assert {
    condition     = length(google_cloud_run_v2_service_iam_member.invoker) == 0
    error_message = "Sin invoker_members nadie puede llamar al servicio."
  }
}

run "invocadores_cuenta_de_servicio_y_grupo" {
  command = plan

  variables {
    invoker_members = [
      "serviceAccount:bnt-dev-caller@bnt-sandbox-test.iam.gserviceaccount.com",
      "group:gcp-desarrolladores@example.com",
    ]
  }

  assert {
    condition     = length(google_cloud_run_v2_service_iam_member.invoker) == 2
    error_message = "Debe crear un invocador por miembro."
  }

  assert {
    condition     = alltrue([for m in google_cloud_run_v2_service_iam_member.invoker : m.role == "roles/run.invoker"])
    error_message = "Los invocadores solo reciben roles/run.invoker."
  }
}

run "acepta_ingreso_balanceador_interno" {
  command = plan

  variables {
    ingress = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  }

  assert {
    condition     = google_cloud_run_v2_service.this.ingress == "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
    error_message = "Debe permitir interno más balanceador."
  }
}

run "acepta_egress_rangos_privados" {
  command = plan

  variables {
    egress = "PRIVATE_RANGES_ONLY"
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].vpc_access[0].egress == "PRIVATE_RANGES_ONLY"
    error_message = "Debe permitir salida solo a rangos privados."
  }
}

run "acepta_us_east4" {
  command = plan

  variables {
    region  = "us-east4"
    image   = "us-east4-docker.pkg.dev/bnt-sandbox-test/bnt-common-images/demo@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/run"
  }

  assert {
    condition     = google_cloud_run_v2_service.this.location == "us-east4"
    error_message = "Debe aceptar us-east4."
  }
}

run "falla_con_ingreso_publico" {
  command = plan

  variables {
    ingress = "INGRESS_TRAFFIC_ALL"
  }

  expect_failures = [var.ingress]
}

run "falla_con_invocador_all_users" {
  command = plan

  variables {
    invoker_members = ["allUsers"]
  }

  expect_failures = [var.invoker_members]
}

run "falla_con_invocador_all_authenticated_users" {
  command = plan

  variables {
    invoker_members = ["allAuthenticatedUsers"]
  }

  expect_failures = [var.invoker_members]
}

run "falla_con_invocador_persona" {
  command = plan

  variables {
    invoker_members = ["user:alguien@example.com"]
  }

  expect_failures = [var.invoker_members]
}

run "falla_con_egress_invalido" {
  command = plan

  variables {
    egress = "NONE"
  }

  expect_failures = [var.egress]
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    region = "europe-west1"
  }

  expect_failures = [var.region]
}

run "falla_con_entorno_invalido" {
  command = plan

  variables {
    env = "staging"
  }

  expect_failures = [var.env]
}

run "falla_con_nombre_demasiado_largo" {
  command = plan

  variables {
    name = "nombre-demasiado-largo-para-la-cuenta"
  }

  expect_failures = [var.name]
}

run "falla_con_imagen_por_etiqueta" {
  command = plan

  variables {
    image = "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-images/demo:latest"
  }

  expect_failures = [var.image]
}

run "falla_con_imagen_fuera_de_artifact_registry" {
  command = plan

  variables {
    image = "docker.io/library/nginx@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.image]
}

run "falla_con_llave_kms_invalida" {
  command = plan

  variables {
    kms_key = "una-llave"
  }

  expect_failures = [var.kms_key]
}

run "falla_con_instancias_maximas_menores_que_minimas" {
  command = plan

  variables {
    min_instances = 3
    max_instances = 2
  }

  expect_failures = [var.max_instances]
}

run "falla_con_rol_editor_en_la_cuenta" {
  command = plan

  variables {
    service_account_roles = ["roles/editor"]
  }

  expect_failures = [var.service_account_roles]
}

run "falla_con_etiquetas_incompletas" {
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

# Cloud Run rechaza los self-link (https://www.googleapis.com/...) con un 400
# al aplicar (visto el 23 nov 2026). Deben fallar al planear.
run "rechaza_la_red_como_self_link" {
  command = plan

  variables {
    network_id = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-dev-vpc"
  }

  expect_failures = [var.network_id]
}

run "rechaza_la_subred_como_self_link" {
  command = plan

  variables {
    subnet_id = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-usc1"
  }

  expect_failures = [var.subnet_id]
}

# CIS 1.6 y 1.8: la cuenta de apply recibe Service Account User solo sobre la
# cuenta del servicio, no sobre todo el proyecto.
run "service_account_user_solo_sobre_la_cuenta_del_servicio" {
  command = plan

  assert {
    condition     = google_service_account_iam_member.apply_act_as.role == "roles/iam.serviceAccountUser"
    error_message = "La cuenta de apply debe recibir Service Account User sobre la cuenta del servicio."
  }

  assert {
    condition     = google_service_account_iam_member.apply_act_as.member == "serviceAccount:${var.apply_service_account}"
    error_message = "Service Account User debe ir a la cuenta de apply recibida."
  }
}

run "falla_con_cuenta_de_apply_mal_escrita" {
  command = plan

  variables {
    apply_service_account = "user:alguien@example.com"
  }

  expect_failures = [var.apply_service_account]
}
