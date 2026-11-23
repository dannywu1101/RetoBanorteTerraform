# Pruebas del módulo config-sync. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  project_id             = "bnt-sandbox-test"
  env                    = "prod"
  cluster_id             = "projects/bnt-sandbox-test/locations/us-central1/clusters/bnt-prod-app-gke"
  workload_identity_pool = "bnt-sandbox-test.svc.id.goog"
  package                = "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-config/prod"
  package_digest         = "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  repository_name        = "bnt-common-config"
  labels = {
    env         = "prod"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "cluster_registrado_en_la_fleet" {
  command = plan

  assert {
    condition     = google_gke_hub_membership.this.membership_id == "bnt-prod-app-gke"
    error_message = "La membresía debe llamarse como el clúster."
  }

  assert {
    condition     = google_gke_hub_membership.this.endpoint[0].gke_cluster[0].resource_link == "//container.googleapis.com/projects/bnt-sandbox-test/locations/us-central1/clusters/bnt-prod-app-gke"
    error_message = "La membresía debe apuntar al clúster del entorno."
  }

  assert {
    condition     = google_gke_hub_feature.configmanagement[0].name == "configmanagement"
    error_message = "Debe activarse la función Config Sync de la fleet."
  }
}

run "sincroniza_un_paquete_fijado_por_digest" {
  command = plan

  assert {
    condition     = google_gke_hub_feature_membership.this.configmanagement[0].config_sync[0].oci[0].sync_repo == "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-config/prod@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    error_message = "El clúster debe jalar exactamente el paquete aprobado, por digest."
  }

  assert {
    condition     = google_gke_hub_feature_membership.this.configmanagement[0].config_sync[0].enabled && google_gke_hub_feature_membership.this.configmanagement[0].config_sync[0].prevent_drift
    error_message = "Config Sync debe estar activo y revertir cambios hechos a mano."
  }

  assert {
    condition     = google_gke_hub_feature_membership.this.configmanagement[0].config_sync[0].source_format == "unstructured"
    error_message = "El paquete son manifiestos sueltos, no la jerarquía de Config Sync."
  }
}

run "identidad_sin_llaves_y_solo_lectura" {
  command = plan

  assert {
    condition     = google_service_account.reconciler.account_id == "bnt-prod-config-sync"
    error_message = "Config Sync debe usar una cuenta propia."
  }

  assert {
    condition     = google_service_account_iam_member.workload_identity.member == "serviceAccount:bnt-sandbox-test.svc.id.goog[config-management-system/root-reconciler]" && google_service_account_iam_member.workload_identity.role == "roles/iam.workloadIdentityUser"
    error_message = "Solo el reconciliador de Config Sync puede actuar como esa cuenta."
  }

  assert {
    condition     = google_artifact_registry_repository_iam_member.reader.role == "roles/artifactregistry.reader" && google_artifact_registry_repository_iam_member.reader.repository == "bnt-common-config"
    error_message = "La cuenta solo debe poder leer el repositorio de paquetes."
  }

  assert {
    condition     = google_gke_hub_feature_membership.this.configmanagement[0].config_sync[0].oci[0].secret_type == "gcpserviceaccount"
    error_message = "La autenticación debe ser por Workload Identity, sin tokens ni llaves."
  }
}

run "no_crea_la_funcion_si_ya_existe_en_el_proyecto" {
  command = plan

  variables {
    create_feature = false
  }

  assert {
    condition     = length(google_gke_hub_feature.configmanagement) == 0
    error_message = "Con create_feature = false no debe crearse la función (es una sola por proyecto)."
  }
}

run "falla_con_paquete_por_etiqueta" {
  command = plan

  variables {
    package = "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-config/prod:latest"
  }

  expect_failures = [var.package]
}

run "falla_con_digest_invalido" {
  command = plan

  variables {
    package_digest = "latest"
  }

  expect_failures = [var.package_digest]
}

run "falla_con_paquete_fuera_de_las_regiones" {
  command = plan

  variables {
    package = "europe-west1-docker.pkg.dev/bnt-sandbox-test/bnt-common-config/prod"
  }

  expect_failures = [var.package]
}
