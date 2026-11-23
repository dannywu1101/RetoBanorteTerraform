# Pruebas del módulo artifact-registry. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  project_id = "bnt-sandbox-test"
  kms_key    = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/ar"
  labels = {
    env         = "common"
    app         = "security"
    owner       = "gcp-seguridad-admins"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "repositorio_docker_cifrado_e_inmutable" {
  command = plan

  assert {
    condition     = google_artifact_registry_repository.this.repository_id == "bnt-common-images" && google_artifact_registry_repository.this.format == "DOCKER"
    error_message = "Debe ser un repositorio Docker con el nombre de la convención."
  }

  assert {
    condition     = google_artifact_registry_repository.this.location == "us-central1"
    error_message = "Por defecto el repositorio vive en us-central1."
  }

  assert {
    condition     = google_artifact_registry_repository.this.kms_key_name == var.kms_key
    error_message = "El repositorio debe cifrarse con la llave propia (regla 4)."
  }

  assert {
    condition     = google_artifact_registry_repository.this.docker_config[0].immutable_tags
    error_message = "Las etiquetas deben ser inmutables: nadie puede sobrescribir una imagen publicada."
  }

  assert {
    condition     = google_artifact_registry_repository.this.labels["managed_by"] == "terraform"
    error_message = "El repositorio debe llevar las etiquetas obligatorias."
  }

  assert {
    condition     = output.url == "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-images"
    error_message = "La salida url debe ser la ruta que usa docker push."
  }
}

run "sin_permisos_por_defecto" {
  command = plan

  assert {
    condition     = length(google_artifact_registry_repository_iam_member.writer) == 0 && length(google_artifact_registry_repository_iam_member.reader) == 0
    error_message = "Sin writers ni readers no debe darse acceso a nadie."
  }
}

run "escritores_y_lectores" {
  command = plan

  variables {
    writers = { build = "serviceAccount:bnt-common-build@bnt-sandbox-test.iam.gserviceaccount.com" }
    readers = { nodos = "serviceAccount:bnt-dev-gke-nodes@bnt-sandbox-test.iam.gserviceaccount.com" }
  }

  assert {
    condition     = google_artifact_registry_repository_iam_member.writer["build"].role == "roles/artifactregistry.writer"
    error_message = "Quien construye solo debe poder subir imágenes, no administrar el repositorio."
  }

  assert {
    condition     = google_artifact_registry_repository_iam_member.reader["nodos"].role == "roles/artifactregistry.reader"
    error_message = "Los lectores solo deben poder bajar imágenes."
  }
}

run "falla_con_permiso_a_una_persona" {
  command = plan

  variables {
    writers = { persona = "user:alguien@example.com" }
  }

  expect_failures = [var.writers]
}

run "falla_con_repositorio_publico" {
  command = plan

  variables {
    readers = { todos = "allUsers" }
  }

  expect_failures = [var.readers]
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    location = "europe-west1"
  }

  expect_failures = [var.location]
}

run "falla_con_llave_de_otra_region" {
  command = plan

  variables {
    kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-common-sec-use4-kr/cryptoKeys/ar"
  }

  expect_failures = [var.kms_key]
}
