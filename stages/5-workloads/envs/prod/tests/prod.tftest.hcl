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
        use4 = {
          self_link             = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-east4/subnetworks/bnt-prod-net-spoke-use4-snet"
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

run "sin_paquete_aprobado_no_hay_gitops" {
  command = plan

  # Explícito: durante un levantamiento el valor por defecto lleva el digest
  # aprobado (PR de promoción) y vuelve a null al limpiar.
  variables {
    gitops_package_digest = null
  }

  assert {
    condition     = length(module.config_sync) == 0
    error_message = "Sin un digest aprobado no debe configurarse Config Sync."
  }
}

run "gitops_jala_el_paquete_aprobado" {
  command = plan

  variables {
    gitops_package_digest = "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  assert {
    condition     = module.config_sync[0].synced_package == "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-config/prod@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    error_message = "prod debe jalar el paquete prod del repositorio común, por digest."
  }
}

run "plano_de_control_cerrado_por_defecto" {
  command = plan

  assert {
    condition     = length(var.master_authorized_cidrs) == 0
    error_message = "Por defecto nadie desde internet puede usar kubectl contra prod."
  }
}

run "falla_si_se_abre_un_rango" {
  command = plan

  variables {
    master_authorized_cidrs = ["203.0.113.0/24"]
  }

  expect_failures = [var.master_authorized_cidrs]
}

# --- Clúster de DR en us-east4 (dr.tf) ---

run "cluster_de_dr_apagado" {
  command = plan

  # Explícito: el PR del levantamiento lo enciende por defecto y el de
  # limpieza lo vuelve a apagar.
  variables {
    dr_cluster_enabled = false
  }

  assert {
    condition     = length(module.gke_dr) == 0
    error_message = "Con el clúster de DR apagado no debe crearse."
  }

  assert {
    condition     = output.gke_dr_cluster == null
    error_message = "Sin clúster de DR la salida debe ser null."
  }
}

run "cluster_de_dr_encendido" {
  command = plan

  variables {
    dr_cluster_enabled = true
  }

  assert {
    condition     = length(module.gke_dr) == 1 && module.gke_dr[0].cluster_name == "bnt-prod-app-gke-dr"
    error_message = "Encendido, debe haber un clúster de DR llamado bnt-prod-app-gke-dr."
  }

  assert {
    condition     = module.gke_dr[0].cluster_name != module.gke.cluster_name
    error_message = "El clúster de DR no puede compartir nombre con el principal (la cuenta de nodos distinta la cubre la prueba del módulo gke)."
  }

  assert {
    condition     = local.dr_region == "us-east4" && local.dr_subnet.self_link == "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-east4/subnetworks/bnt-prod-net-spoke-use4-snet"
    error_message = "El clúster de DR debe vivir en us-east4, en la subred de DR."
  }

  assert {
    condition     = local.dr_keys["gke"] == "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/gke"
    error_message = "El clúster de DR debe cifrar con la llave gke del keyring de us-east4."
  }

  # El clúster principal no cambia de sitio ni de llave.
  assert {
    condition     = module.gke.cluster_name == "bnt-prod-app-gke" && local.keys["gke"] == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-sec-usc1-kr/cryptoKeys/gke"
    error_message = "Encender el DR no debe tocar el clúster principal."
  }

  # Workload Identity: el pool es por proyecto, así que el mismo permiso sirve
  # para la cuenta app/app de los dos clústeres. No debe aparecer otro miembro.
  assert {
    condition     = module.gke_dr[0].workload_identity_pool == module.gke.workload_identity_pool && google_service_account_iam_member.app_workload_identity.member == "serviceAccount:bnt-sandbox-test.svc.id.goog[app/app]"
    error_message = "La cuenta de la app debe poder usarse desde el clúster de DR con el permiso existente."
  }
}

run "cluster_de_dr_privado" {
  command = plan

  variables {
    dr_cluster_enabled = true
  }

  # Privado (nodos sin IP pública, plano de control sin redes autorizadas y
  # endpoint DNS cerrado) lo fija el módulo gke y lo cubren sus pruebas; aquí
  # se comprueba que la raíz no lo abre.
  assert {
    condition     = length(var.master_authorized_cidrs) == 0
    error_message = "Por defecto nadie desde internet puede usar kubectl contra el clúster de DR."
  }

  assert {
    condition     = var.deletion_protection
    error_message = "El clúster de DR hereda la protección contra borrado de prod."
  }
}

# --- Endpoint DNS del plano de control (ADR 0013, sección Prod) ---
# Se lee la salida control_plane_access de cada clúster, que el módulo toma del
# recurso: comprueba lo que le llega a cada clúster, no solo la variable.

run "endpoint_dns_cerrado_por_defecto_en_ambos_clusters" {
  command = plan

  variables {
    dr_cluster_enabled = true
  }

  assert {
    condition     = var.dns_endpoint_external_access == false
    error_message = "Por defecto el endpoint DNS de prod debe quedar cerrado a internet."
  }

  assert {
    condition     = module.gke.control_plane_access.dns_external_traffic == false && module.gke_dr[0].control_plane_access.dns_external_traffic == false
    error_message = "Apagado, ninguno de los dos clústeres de prod debe aceptar tráfico externo en su endpoint DNS."
  }

  assert {
    condition     = module.gke.control_plane_access.authorized_cidrs == 0 && module.gke_dr[0].control_plane_access.authorized_cidrs == 0
    error_message = "Apagado, el endpoint por IP de los dos clústeres debe seguir con 0 redes autorizadas."
  }
}

run "endpoint_dns_abierto_en_ambos_clusters" {
  command = plan

  variables {
    dr_cluster_enabled           = true
    dns_endpoint_external_access = true
  }

  assert {
    condition     = module.gke.control_plane_access.dns_external_traffic
    error_message = "Encendido, el clúster principal de prod debe aceptar tráfico externo en su endpoint DNS."
  }

  assert {
    condition     = module.gke_dr[0].control_plane_access.dns_external_traffic
    error_message = "Encendido, el clúster de DR debe aceptar tráfico externo en su endpoint DNS."
  }

  assert {
    condition     = module.gke.control_plane_access.authorized_cidrs == 0 && module.gke_dr[0].control_plane_access.authorized_cidrs == 0
    error_message = "Abrir el endpoint DNS no debe abrir el endpoint por IP: 0 redes autorizadas en los dos clústeres."
  }
}

run "endpoint_dns_abierto_sin_cluster_de_dr" {
  command = plan

  variables {
    dns_endpoint_external_access = true
    dr_cluster_enabled           = false
  }

  assert {
    condition     = module.gke.control_plane_access.dns_external_traffic && length(module.gke_dr) == 0
    error_message = "Con el DR apagado, encender el endpoint DNS solo abre el clúster principal y no crea el de DR."
  }
}

run "falla_si_la_red_de_dr_no_tiene_rangos_de_gke" {
  command = plan

  variables {
    dr_cluster_enabled = true
  }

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
          use4 = {
            self_link             = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-east4/subnetworks/bnt-prod-net-spoke-use4-snet"
            secondary_range_names = []
          }
        }
      }
    }
  }

  expect_failures = [output.gke_dr_cluster]
}

# --- Backup and DR para Cloud SQL (ADR 0023, backup.tf) ---
# Se lee la salida native_backups_enabled del módulo cloud-sql, que la toma del
# recurso: comprueba lo que le llega a la instancia, no solo la variable.

run "backup_dr_apagado_por_defecto_y_respaldos_nativos" {
  command = plan

  assert {
    condition     = var.backup_dr_enabled == false && length(module.backup_dr) == 0
    error_message = "Por defecto prod no debe crear bóveda, plan ni asociación de Backup and DR."
  }

  assert {
    condition     = module.sql.native_backups_enabled == true
    error_message = "Con Backup and DR apagado, Cloud SQL de prod debe seguir con sus respaldos nativos."
  }
}

run "backup_dr_encendido_apaga_los_respaldos_nativos" {
  command = plan

  variables {
    backup_dr_enabled = true
  }

  assert {
    condition     = length(module.backup_dr) == 1
    error_message = "Encendido, prod debe crear la bóveda, el plan y la asociación de Backup and DR."
  }

  assert {
    condition     = module.sql.native_backups_enabled == false
    error_message = "Encendido, Cloud SQL de prod debe apagar sus respaldos nativos (una instancia no puede usar los dos)."
  }

  # La asociación va a la PRIMARIA (Backup and DR no asocia réplicas).
  assert {
    condition     = local.backup_dr_instance == module.sql.instance_name && local.backup_dr_instance == "bnt-prod-app-sql"
    error_message = "Backup and DR debe asociarse a la instancia principal de Cloud SQL, no a la réplica."
  }

  assert {
    condition     = local.backup_dr_settings.start_hour == 9 && local.backup_dr_settings.retention_days == 30
    error_message = "El respaldo debe empezar a las 09:00 UTC y conservarse 30 días (CLAUDE.md §3.6)."
  }
}

run "backup_dr_sigue_el_sufijo_de_la_instancia" {
  command = plan

  variables {
    backup_dr_enabled = true
    sql_name_suffix   = "d"
  }

  assert {
    condition     = local.backup_dr_instance == "bnt-prod-app-sql-d"
    error_message = "Con sufijo, Backup and DR debe asociarse a la instancia con ese nombre."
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

run "ingreso_publico_apagado_por_defecto" {
  command = plan

  assert {
    condition     = length(google_compute_global_forwarding_rule.public) == 0 && output.public_ingress_ip == null
    error_message = "La IP y el balanceador público no deben existir por defecto."
  }
}

run "ingreso_global_https_con_cloud_armor" {
  command = apply

  variables {
    public_ingress = {
      domain = "demo.example.com"
      zonal_neg_ids = [
        "projects/bnt-sandbox-test/zones/us-central1-a/networkEndpointGroups/demo-primary",
        "projects/bnt-sandbox-test/zones/us-east4-a/networkEndpointGroups/demo-dr",
      ]
    }
  }

  override_resource {
    target = google_service_account.app
    values = {
      email = "bnt-prod-app@bnt-sandbox-test.iam.gserviceaccount.com"
      name  = "projects/bnt-sandbox-test/serviceAccounts/bnt-prod-app@bnt-sandbox-test.iam.gserviceaccount.com"
    }
  }

  override_resource {
    target = module.gke.google_service_account.nodes
    values = {
      email = "bnt-prod-gke-nodes@bnt-sandbox-test.iam.gserviceaccount.com"
      name  = "projects/bnt-sandbox-test/serviceAccounts/bnt-prod-gke-nodes@bnt-sandbox-test.iam.gserviceaccount.com"
    }
  }

  override_resource {
    target = module.cloud_armor[0].google_compute_security_policy.this
    values = { self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/securityPolicies/bnt-prod-sec-armor-policy" }
  }

  assert {
    condition     = length(google_compute_backend_service.public[0].backend) == 2
    error_message = "El balanceador debe aceptar NEGs de las dos regiones."
  }

  assert {
    condition     = google_compute_backend_service.public[0].security_policy == module.cloud_armor[0].policy_self_link
    error_message = "El backend debe aplicar la política de Cloud Armor."
  }

  assert {
    condition     = google_compute_global_forwarding_rule.public[0].port_range == "443" && google_compute_managed_ssl_certificate.public[0].managed[0].domains[0] == "demo.example.com"
    error_message = "El ingreso debe escuchar HTTPS con un certificado para el dominio configurado."
  }

  assert {
    condition = (
      google_monitoring_uptime_check_config.public[0].period == "60s" &&
      google_monitoring_uptime_check_config.public[0].http_check[0].validate_ssl &&
      google_monitoring_uptime_check_config.public[0].monitored_resource[0].labels.host == "demo.example.com"
    )
    error_message = "Monitoring debe medir el endpoint público cada minuto y verificar su certificado TLS."
  }
}

run "mig_regional_opcional" {
  command = plan

  variables {
    compute_mig_image = "projects/bnt-sandbox-test/global/images/bnt-app-v1"
  }

  assert {
    condition     = output.compute_mig_name == "bnt-prod-app-mig"
    error_message = "La raíz de prod debe poder crear un MIG cuando se proporciona la imagen."
  }
}
