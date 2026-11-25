# Pruebas de 5-workloads/qa. Los estados de 3-networks y 2-security se simulan
# con override_data: no hace falta GCP ni credenciales.

mock_provider "google" {}

override_data {
  target = data.terraform_remote_state.network
  values = {
    outputs = {
      project_id             = "bnt-sandbox-test"
      network_id             = "projects/bnt-sandbox-test/global/networks/bnt-qa-net-spoke-vpc"
      network_self_link      = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-qa-net-spoke-vpc"
      psa_connection_peering = "servicenetworking-googleapis-com"
      subnets = {
        usc1 = {
          id                    = "projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-qa-net-spoke-usc1-snet"
          self_link             = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-qa-net-spoke-usc1-snet"
          secondary_range_names = ["gke-pods", "gke-services"]
        }
      }
    }
  }
}

# Se simulan también los keyrings de dev y prod para comprobar que qa no toma
# una llave de otro entorno.
override_data {
  target = data.terraform_remote_state.security
  values = {
    outputs = {
      kms_keys = {
        dev-usc1 = {
          sql     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/sql"
          gcs     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gcs"
          gke     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gke"
          secrets = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/secrets"
        }
        qa-usc1 = {
          sql     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-qa-sec-usc1-kr/cryptoKeys/sql"
          gcs     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-qa-sec-usc1-kr/cryptoKeys/gcs"
          gke     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-qa-sec-usc1-kr/cryptoKeys/gke"
          secrets = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-qa-sec-usc1-kr/cryptoKeys/secrets"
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

override_data {
  target = data.terraform_remote_state.bootstrap
  values = {
    outputs = {
      apply_service_account = "bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com"
    }
  }
}

variables {
  state_bucket = "bnt-common-tfstate-test"
  cost_center  = "test"
}

run "usa_las_llaves_de_qa" {
  command = plan

  assert {
    condition     = local.keys["sql"] == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-qa-sec-usc1-kr/cryptoKeys/sql"
    error_message = "Cloud SQL de qa debe usar la llave sql del keyring de qa."
  }

  assert {
    condition     = local.keys["gcs"] == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-qa-sec-usc1-kr/cryptoKeys/gcs"
    error_message = "El bucket de qa debe usar la llave gcs del keyring de qa."
  }

  assert {
    condition     = local.keys["gke"] == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-qa-sec-usc1-kr/cryptoKeys/gke"
    error_message = "El clúster de qa debe usar la llave gke del keyring de qa."
  }
}

run "nombres_con_la_convencion" {
  command = plan

  assert {
    condition     = output.gke_cluster == "bnt-qa-app-gke"
    error_message = "El clúster debe llamarse bnt-qa-app-gke."
  }

  assert {
    condition     = module.sql.instance_name == "bnt-qa-app-sql"
    error_message = "Cloud SQL debe llamarse bnt-qa-app-sql."
  }

  assert {
    condition     = output.data_bucket == "bnt-qa-app-data-123456789012"
    error_message = "El bucket de datos debe seguir la convención de nombres."
  }
}

run "etiquetas_de_banorte" {
  command = plan

  assert {
    condition     = toset(keys(local.labels)) == toset(["env", "app", "owner", "cost_center", "managed_by"])
    error_message = "Los recursos deben llevar las cinco etiquetas de Banorte."
  }

  assert {
    condition     = local.labels.env == "qa" && local.labels.managed_by == "terraform"
    error_message = "Las etiquetas deben decir env = qa y managed_by = terraform."
  }
}

# El módulo cloud-sql rechaza la alta disponibilidad con db-f1-micro, así que
# este plan solo pasa si la raíz la pide sin HA. Que no haya IP pública lo fija
# el propio módulo (ipv4_enabled = false, sin variable para cambiarlo) y lo
# cubren sus pruebas.
run "cloud_sql_sin_ha_ni_replica" {
  command = plan

  assert {
    condition     = var.sql_tier == "db-f1-micro"
    error_message = "qa debe usar la máquina compartida más chica, que no admite alta disponibilidad."
  }

  assert {
    condition     = module.sql.dr_replica_name == null
    error_message = "qa no lleva réplica de DR."
  }
}

run "qa_borrable_en_el_sandbox" {
  command = plan

  assert {
    condition     = var.deletion_protection == false
    error_message = "qa debe poder apagarse en el sandbox."
  }
}

run "cuenta_de_la_aplicacion" {
  command = plan

  assert {
    condition     = google_service_account.app.account_id == "bnt-qa-app"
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

run "plano_de_control_cerrado_por_defecto" {
  command = plan

  assert {
    condition     = length(var.master_authorized_cidrs) == 0
    error_message = "Por defecto nadie desde internet puede usar kubectl contra qa."
  }
}

run "acepta_una_ip_individual_temporal" {
  command = plan

  variables {
    master_authorized_cidrs = ["203.0.113.7/32"]
  }
}

run "falla_si_se_abre_un_rango" {
  command = plan

  variables {
    master_authorized_cidrs = ["203.0.113.0/24"]
  }

  expect_failures = [var.master_authorized_cidrs]
}

run "falla_si_se_abre_a_internet" {
  command = plan

  variables {
    master_authorized_cidrs = ["0.0.0.0/0"]
  }

  expect_failures = [var.master_authorized_cidrs]
}

# Igual que prod: la raíz no tiene la variable deploy_from_pipeline ni le pasa
# dns_endpoint_external_access al módulo gke, cuyo valor por defecto es false.
# Como no hay nada que leer en el plan, se comprueba sobre el código de la raíz.
run "sin_despliegue_desde_el_pipeline" {
  command = plan

  assert {
    condition = alltrue([
      for f in fileset(path.module, "*.tf") :
      !can(regex("deploy_from_pipeline|dns_endpoint_external_access", file("${path.module}/${f}")))
    ])
    error_message = "qa no debe abrir el endpoint DNS del plano de control (ADR 0013 es solo para dev)."
  }
}

# Los extras de dev (servidor LLM, Redis, Cloud Run, balanceador interno) y el
# GitOps de prod no existen en qa: ni sus archivos ni sus módulos.
run "sin_los_extras_de_dev_ni_gitops" {
  command = plan

  assert {
    condition     = fileset(path.module, "*.tf") == toset(["backend.tf", "main.tf", "outputs.tf", "providers.tf", "variables.tf", "versions.tf"])
    error_message = "qa solo debe tener los archivos base: sin llm.tf, redis.tf, run.tf, ilb.tf ni gitops.tf."
  }

  assert {
    condition = alltrue([
      for f in fileset(path.module, "*.tf") :
      !can(regex("modules/(llm-server|memorystore|cloud-run|internal-lb|config-sync|filestore)", file("${path.module}/${f}")))
    ])
    error_message = "qa no debe llamar a los módulos de los extras."
  }
}

# CIS 1.6 y 1.8: la cuenta de apply sale del estado de 0-bootstrap y se pasa a
# los módulos que crean cuentas, que le dan Service Account User solo sobre
# ellas.
run "service_account_user_por_cuenta_para_la_cuenta_de_apply" {
  command = plan

  assert {
    condition     = local.apply_sa == "bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com"
    error_message = "La cuenta de apply debe salir del estado de 0-bootstrap."
  }
}
