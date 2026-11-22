# Pruebas de 5-workloads/prod. Los estados de 3-networks y 2-security se simulan
# con override_data: no hace falta GCP ni credenciales.

mock_provider "google" {}

override_data {
  target = data.terraform_remote_state.network
  values = {
    outputs = {
      project_id             = "bnt-sandbox-test"
      network_id             = "projects/bnt-sandbox-test/global/networks/bnt-prod-net-spoke-vpc"
      network_self_link      = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-prod-net-spoke-vpc"
      psa_connection_peering = "servicenetworking-googleapis-com"
      subnets = {
        usc1 = {
          self_link             = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-prod-net-spoke-usc1-snet"
          secondary_range_names = ["gke-pods", "gke-services"]
        }
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.security
  values = {
    outputs = {
      kms_keys = {
        prod-use4 = {
          sql     = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/sql"
          gcs     = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/gcs"
          gke     = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/gke"
          secrets = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/secrets"
        }
        prod-usc1 = {
          sql     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/sql"
          gcs     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/gcs"
          gke     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/gke"
          secrets = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/secrets"
        }
      }
    }
  }
}

override_data {
  target = data.google_project.this
  values = { number = "123456789012" }
}

variables {
  state_bucket = "bnt-common-tfstate-test"
  cost_center  = "test"
}

run "usa_las_llaves_de_prod" {
  command = plan

  assert {
    condition     = local.keys["sql"] == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/sql"
    error_message = "prod debe usar las llaves de su keyring."
  }

  assert {
    condition     = module.data.name == "bnt-prod-app-data-123456789012"
    error_message = "El bucket de datos debe seguir la convención de nombres."
  }
}

run "prod_con_alta_disponibilidad_y_dr" {
  command = plan

  assert {
    condition     = var.sql_tier == "db-custom-2-7680" && var.deletion_protection
    error_message = "prod debe usar una máquina dedicada y estar protegido contra borrado."
  }

  assert {
    condition     = module.sql.dr_replica_name == "bnt-prod-app-sql-dr"
    error_message = "prod debe tener la réplica de DR."
  }
}

run "cuenta_de_la_aplicacion" {
  command = plan

  assert {
    condition     = google_service_account.app.account_id == "bnt-prod-app"
    error_message = "La aplicación debe tener su propia cuenta."
  }

  assert {
    condition     = toset(keys(google_project_iam_member.app)) == toset(["roles/cloudsql.client", "roles/cloudsql.instanceUser"])
    error_message = "La cuenta de la app solo debe poder conectarse a Cloud SQL."
  }

  assert {
    condition     = google_service_account_iam_member.app_workload_identity.member == "serviceAccount:bnt-sandbox-test.svc.id.goog[app/app]"
    error_message = "La cuenta de Kubernetes app/app debe poder actuar como la cuenta de la app."
  }
}
