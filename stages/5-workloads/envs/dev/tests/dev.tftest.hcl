# Pruebas de 5-workloads/dev. Los estados de 3-networks y 2-security se simulan
# con override_data: no hace falta GCP ni credenciales.

mock_provider "google" {}

override_data {
  target = data.terraform_remote_state.network
  values = {
    outputs = {
      project_id             = "bnt-sandbox-test"
      network_id             = "projects/bnt-sandbox-test/global/networks/bnt-dev-net-spoke-vpc"
      network_self_link      = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-dev-net-spoke-vpc"
      psa_connection_peering = "servicenetworking-googleapis-com"
      firewall_policy_name   = "bnt-dev-net-fw-policy"
      subnets = {
        usc1 = {
          id                    = "projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"
          self_link             = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"
          cidr                  = "10.10.0.0/20"
          secondary_range_names = ["gke-pods", "gke-services"]
        }
      }
      proxy_only_subnets = {
        usc1 = {
          id        = "projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-proxy-snet"
          self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-proxy-snet"
          name      = "bnt-dev-net-spoke-usc1-proxy-snet"
          region    = "us-central1"
          cidr      = "10.10.32.0/23"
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
        dev-usc1 = {
          sql       = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/sql"
          gcs       = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gcs"
          gke       = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gke"
          secrets   = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/secrets"
          redis     = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/redis"
          filestore = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/filestore"
          run       = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/run"
        }
      }
      image_repository_url = "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-images"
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

run "usa_las_llaves_de_dev" {
  command = plan

  assert {
    condition     = local.keys["sql"] == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/sql"
    error_message = "dev debe usar las llaves de su keyring."
  }

  assert {
    condition     = module.data.name == "bnt-dev-app-data-123456789012"
    error_message = "El bucket de datos debe seguir la convención de nombres."
  }
}

run "dev_barato_y_borrable" {
  command = plan

  assert {
    condition     = var.sql_tier == "db-f1-micro" && var.deletion_protection == false
    error_message = "dev debe usar la máquina más chica y poder borrarse."
  }
}

run "cuenta_de_la_aplicacion" {
  command = plan

  assert {
    condition     = google_service_account.app.account_id == "bnt-dev-app"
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
    error_message = "Por defecto nadie desde internet puede usar kubectl contra el clúster."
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

run "dev_permite_desplegar_desde_el_pipeline" {
  command = plan

  assert {
    condition     = var.deploy_from_pipeline
    error_message = "En dev el pipeline despliega por el endpoint DNS (ADR 0013)."
  }
}

run "servidor_llm_apagado_por_defecto" {
  command = plan

  # Explícito: un PR de prueba puede encenderlo por defecto un rato y otro lo
  # vuelve a apagar.
  variables {
    llm_server_enabled = false
  }

  assert {
    condition     = length(module.llm) == 0 && output.llm_endpoint == null && output.llm_instance == null && output.llm_token_secret == null
    error_message = "El servidor LLM cuesta: por defecto no debe existir (ni la VM, ni su secreto, ni sus reglas)."
  }
}

run "servidor_llm_encendido" {
  command = plan

  variables {
    llm_server_enabled = true
  }

  # El rango de pods sale del clúster (en GCP lo llena GKE); aquí se fija al
  # planear para poder comprobar que llega al firewall.
  override_resource {
    target          = module.gke.google_container_cluster.this
    override_during = plan
    values = {
      ip_allocation_policy = { cluster_ipv4_cidr_block = "10.10.64.0/18" }
    }
  }

  assert {
    condition     = length(module.llm) == 1 && module.llm[0].instance_name == "bnt-dev-app-llm"
    error_message = "dev debe crear el servidor LLM con la convención de nombres."
  }

  assert {
    condition     = output.llm_instance == "bnt-dev-app-llm"
    error_message = "La raíz debe exponer el nombre de la VM."
  }

  assert {
    condition     = module.llm[0].client_cidrs == tolist(["10.10.64.0/18"])
    error_message = "Al LLM solo deben entrar los pods de dev (rango de pods del clúster), no toda la red."
  }

  assert {
    condition     = output.llm_token_secret == "projects/bnt-sandbox-test/secrets/bnt-dev-llm-token"
    error_message = "La raíz debe exponer el ID del secreto del token (no su valor)."
  }
}


# --- Memorystore (ADR 0017) ---

run "redis_apagado_por_defecto" {
  command = plan

  # Explícito: un PR de prueba puede encenderlo por defecto un rato y otro lo
  # vuelve a apagar.
  variables {
    redis_enabled = false
  }

  assert {
    condition     = length(module.redis) == 0 && output.redis_host == null && output.redis_port == null
    error_message = "Redis cuesta mientras existe: por defecto no debe crearse."
  }

  # Apagado tampoco hay secreto ni permisos sobre él.
  assert {
    condition     = output.redis_auth_secret_id == null
    error_message = "Con Redis apagado no debe existir el secreto de su contraseña."
  }
}

# ADR 0017, sección "Contraseña para la aplicación": la raíz pide al módulo que
# copie la contraseña a un secreto con la llave secrets de dev y que solo la
# cuenta de la app pueda leerlo.
run "redis_encendido_copia_la_contrasena_para_la_app" {
  command = plan

  variables {
    redis_enabled = true
  }

  # El correo de la cuenta no se conoce al planear (la raíz usa el del recurso
  # para que el permiso espere a que la cuenta exista); se fija aquí.
  override_resource {
    target          = google_service_account.app
    override_during = plan
    values = {
      email = "bnt-dev-app@bnt-sandbox-test.iam.gserviceaccount.com"
      name  = "projects/bnt-sandbox-test/serviceAccounts/bnt-dev-app@bnt-sandbox-test.iam.gserviceaccount.com"
    }
  }

  assert {
    condition     = output.redis_auth_secret_id == "bnt-dev-app-redis-auth"
    error_message = "Con Redis encendido debe crearse el secreto bnt-dev-app-redis-auth."
  }

  # Lo que la raíz le pasa al módulo, leído de vuelta por sus salidas.
  assert {
    condition     = module.redis[0].auth_secret_kms_key == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/secrets"
    error_message = "El secreto debe cifrarse con la llave secrets de dev, no con la de Redis ni la de otro entorno."
  }

  assert {
    condition     = module.redis[0].auth_secret_accessors == { app = "roles/secretmanager.secretAccessor serviceAccount:bnt-dev-app@bnt-sandbox-test.iam.gserviceaccount.com" }
    error_message = "Solo la cuenta de la aplicación de dev debe poder leer la contraseña, con secretAccessor."
  }
}

run "redis_encendido_con_su_llave_y_en_la_red_de_dev" {
  command = plan

  variables {
    redis_enabled = true
  }

  assert {
    condition     = length(module.redis) == 1 && module.redis[0].name == "bnt-dev-app-redis"
    error_message = "Con redis_enabled = true debe crearse la instancia con la convención de nombres."
  }

  # Lo que la raíz le pasa al módulo, leído de vuelta por sus salidas.
  assert {
    condition     = module.redis[0].kms_key == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/redis"
    error_message = "Redis debe cifrarse con la llave redis de dev, no con la de otro servicio."
  }

  assert {
    condition     = module.redis[0].network == "projects/bnt-sandbox-test/global/networks/bnt-dev-net-spoke-vpc"
    error_message = "Redis solo debe alcanzarse desde la VPC de dev."
  }
}

# --- Cloud Run ---

run "cloud_run_apagado_por_defecto" {
  command = plan

  # Explícito: un PR de prueba puede encenderlo por defecto un rato y otro lo
  # vuelve a apagar.
  variables {
    run_image_digest = null
    ilb_enabled      = false
  }

  assert {
    condition     = length(module.run) == 0 && output.run_uri == null && output.run_service_account == null
    error_message = "Sin un digest aprobado no debe crearse el servicio de Cloud Run."
  }
}

run "cloud_run_encendido_con_la_imagen_por_digest_y_su_llave" {
  command = plan

  variables {
    run_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  assert {
    condition     = length(module.run) == 1 && module.run[0].name == "bnt-dev-run-demo"
    error_message = "Con un digest debe crearse el servicio con la convención de nombres."
  }

  # Lo que la raíz le pasa al módulo, leído de vuelta por sus salidas.
  assert {
    condition     = module.run[0].image == "us-central1-docker.pkg.dev/bnt-sandbox-test/bnt-common-images/demo@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    error_message = "La imagen debe ser la demo del repositorio de 2-security, por digest."
  }

  assert {
    condition     = module.run[0].kms_key == "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/run"
    error_message = "Cloud Run debe cifrarse con la llave run de dev, no con la de otro servicio."
  }

  assert {
    condition     = module.run[0].invokers == toset(["serviceAccount:bnt-dev-app@bnt-sandbox-test.iam.gserviceaccount.com"])
    error_message = "Solo la cuenta de la aplicación de dev debe poder invocar el servicio."
  }
}

run "cloud_run_rechaza_una_etiqueta" {
  command = plan

  variables {
    run_image_digest = "latest"
  }

  expect_failures = [var.run_image_digest]
}

# --- Balanceador interno hacia Cloud Run ---

run "balanceador_apagado_por_defecto" {
  command = plan

  # Explícito: un PR de prueba puede encenderlo por defecto un rato y otro lo
  # vuelve a apagar.
  variables {
    run_image_digest = null
    ilb_enabled      = false
  }

  assert {
    condition     = length(module.ilb) == 0 && length(google_compute_region_network_endpoint_group.run) == 0 && output.ilb_ip == null
    error_message = "El balanceador cuesta mientras existe: por defecto no debe crearse."
  }
}

run "balanceador_apagado_aunque_cloud_run_este_encendido" {
  command = plan

  variables {
    run_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    ilb_enabled      = false
  }

  assert {
    condition     = length(module.run) == 1 && length(module.ilb) == 0 && length(google_compute_region_network_endpoint_group.run) == 0
    error_message = "Encender Cloud Run no debe crear el balanceador: tiene su propio interruptor."
  }
}

run "balanceador_encendido_apunta_a_cloud_run_por_http" {
  command = plan

  variables {
    run_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    ilb_enabled      = true
  }

  assert {
    condition     = length(module.ilb) == 1
    error_message = "Con ilb_enabled = true y Cloud Run encendido debe crearse el balanceador."
  }

  assert {
    condition     = google_compute_region_network_endpoint_group.run[0].network_endpoint_type == "SERVERLESS" && google_compute_region_network_endpoint_group.run[0].cloud_run[0].service == "bnt-dev-run-demo"
    error_message = "El NEG debe ser serverless y apuntar al servicio de Cloud Run de dev."
  }

  # Un backend serverless no lleva health check.
  assert {
    condition     = module.ilb[0].health_check_id == null
    error_message = "El backend hacia Cloud Run debe ser de tipo serverless_neg."
  }

  # Sin certificado ni dominio solo hay listener HTTP (deuda documentada).
  assert {
    condition     = keys(module.ilb[0].forwarding_rule_ids) == ["http"]
    error_message = "Mientras no haya certificado, el balanceador de dev solo debe escuchar en HTTP."
  }
}

# Lo que la raíz le pasa al módulo, leído de vuelta por sus salidas. El ID del
# NEG no se conoce al planear, así que se fija aquí para poder compararlo.
run "balanceador_cableado_a_la_red_de_dev_y_al_neg" {
  command = plan

  variables {
    run_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    ilb_enabled      = true
  }

  override_resource {
    target          = google_compute_region_network_endpoint_group.run
    override_during = plan
    values = {
      id = "projects/bnt-sandbox-test/regions/us-central1/networkEndpointGroups/bnt-dev-run-demo-neg"
    }
  }

  assert {
    condition     = module.ilb[0].network == "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-dev-net-spoke-vpc"
    error_message = "El balanceador debe vivir en la VPC de dev."
  }

  assert {
    condition     = module.ilb[0].subnetwork == "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"
    error_message = "La IP del balanceador debe salir de la subred de dev en us-central1."
  }

  assert {
    condition     = module.ilb[0].proxy_only_subnet_id == "projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-proxy-snet"
    error_message = "El balanceador debe encadenarse a la subred proxy-only de dev."
  }

  assert {
    condition     = module.ilb[0].backend_groups == toset(["projects/bnt-sandbox-test/regions/us-central1/networkEndpointGroups/bnt-dev-run-demo-neg"])
    error_message = "El único backend del balanceador debe ser el NEG de Cloud Run."
  }
}

run "balanceador_sin_cloud_run_se_rechaza" {
  command = plan

  variables {
    ilb_enabled      = true
    run_image_digest = null
  }

  expect_failures = [var.ilb_enabled]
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

# --- Sonda hacia la oficina simulada ---

run "sonda_onprem_apagada_por_defecto" {
  command = plan

  # Explícito: un PR de prueba puede encenderla un rato.
  variables {
    onprem_probe_enabled = false
  }

  assert {
    condition     = length(google_compute_instance.onprem_probe) == 0 && length(google_service_account.onprem_probe) == 0 && output.onprem_probe_instance == null
    error_message = "La sonda de la oficina simulada debe estar apagada por defecto (ni VM ni cuenta)."
  }
}

run "sonda_onprem_encendida" {
  command = plan

  variables {
    onprem_probe_enabled = true
  }

  assert {
    condition     = length(google_compute_instance.onprem_probe) == 1 && google_compute_instance.onprem_probe[0].name == "bnt-dev-app-onprem-probe" && output.onprem_probe_instance == "bnt-dev-app-onprem-probe"
    error_message = "La sonda debe llamarse bnt-dev-app-onprem-probe."
  }

  assert {
    condition     = length(google_compute_instance.onprem_probe[0].network_interface[0].access_config) == 0
    error_message = "La sonda no puede tener IP pública."
  }

  assert {
    condition     = google_compute_instance.onprem_probe[0].shielded_instance_config[0].enable_secure_boot && google_compute_instance.onprem_probe[0].shielded_instance_config[0].enable_vtpm && google_compute_instance.onprem_probe[0].shielded_instance_config[0].enable_integrity_monitoring
    error_message = "La sonda debe ser Shielded VM."
  }

  assert {
    condition     = google_compute_instance.onprem_probe[0].boot_disk[0].initialize_params[0].type == "pd-standard" && endswith(google_compute_instance.onprem_probe[0].boot_disk[0].kms_key_self_link, "/cryptoKeys/gke")
    error_message = "Disco pd-standard (sin cuota de SSD) cifrado con la llave gke de dev."
  }

  assert {
    condition     = google_compute_instance.onprem_probe[0].machine_type == "e2-micro" && google_compute_instance.onprem_probe[0].metadata["enable-oslogin"] == "TRUE" && google_compute_instance.onprem_probe[0].metadata["block-project-ssh-keys"] == "TRUE" && google_compute_instance.onprem_probe[0].metadata["serial-port-enable"] == "FALSE"
    error_message = "e2-micro con OS Login, sin llaves SSH de proyecto y sin consola serie interactiva."
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : contains(keys(google_compute_instance.onprem_probe[0].labels), k)])
    error_message = "La sonda debe llevar las 5 etiquetas obligatorias."
  }

  assert {
    condition     = length(google_service_account_iam_member.onprem_probe_apply_act_as) == 1
    error_message = "La cuenta de apply debe poder actuar como la cuenta de la sonda."
  }

  assert {
    condition     = strcontains(google_compute_instance.onprem_probe[0].metadata_startup_script, "PRUEBA-ONPREM") && strcontains(google_compute_instance.onprem_probe[0].metadata_startup_script, "host.oficina.bnt.internal")
    error_message = "El script de arranque debe correr la prueba y marcar sus líneas con PRUEBA-ONPREM."
  }
}

run "filestore_apagado_por_defecto" {
  command = plan

  assert {
    condition     = length(module.filestore) == 0 && output.filestore_export_path == null
    error_message = "Filestore debe estar apagado por defecto."
  }
}

run "filestore_privado_en_dev" {
  command = plan

  variables {
    filestore_enabled = true
  }

  assert {
    condition     = module.filestore[0].name == "bnt-dev-app-filestore"
    error_message = "Con el interruptor habilitado, dev debe planear un Filestore privado."
  }
}

run "balanceador_https_con_certificado_regional" {
  command = plan

  variables {
    run_image_digest       = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    ilb_enabled            = true
    ilb_https_certificates = ["projects/bnt-sandbox-test/locations/us-central1/certificates/demo"]
  }

  assert {
    condition     = keys(module.ilb[0].forwarding_rule_ids) == ["https"]
    error_message = "Con un certificado regional, el balanceador debe escuchar únicamente en HTTPS."
  }
}

run "sql_conserva_el_nombre_por_defecto" {
  command = plan

  assert {
    condition     = module.sql.instance_name == "bnt-dev-app-sql"
    error_message = "Sin sufijo, la base de dev debe conservar el nombre bnt-dev-app-sql (no se reemplaza)."
  }
}

run "sql_usa_el_sufijo_propio_de_dev" {
  command = plan

  variables {
    dev_sql_name_suffix = "b"
  }

  assert {
    condition     = module.sql.instance_name == "bnt-dev-app-sql-b"
    error_message = "Con dev_sql_name_suffix, la base de dev debe llamarse bnt-dev-app-sql-<sufijo>."
  }
}

run "sql_sufijo_de_dev_invalido" {
  command = plan

  variables {
    dev_sql_name_suffix = "con-guion"
  }

  expect_failures = [var.dev_sql_name_suffix]
}

run "gke_cifra_discos_de_arranque_con_cmek" {
  command = plan

  assert {
    # El módulo gke ya prueba que encrypt_boot_disks pone la llave en
    # auto_provisioning_defaults; aquí solo se fija el valor por defecto.
    condition     = var.gke_boot_disk_cmek_enabled
    error_message = "dev debe cifrar por defecto los discos de arranque de GKE con CMEK (regla 4)."
  }
}
