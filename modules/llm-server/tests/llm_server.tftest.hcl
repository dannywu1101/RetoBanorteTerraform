# Pruebas del módulo llm-server. Proveedor simulado: no tocan GCP.

# Las pruebas con apply necesitan un nombre válido de cuenta: el proveedor
# valida service_account_id de google_service_account_iam_member (CIS 1.6).
mock_provider "google" {
  mock_resource "google_service_account" {
    defaults = {
      name  = "projects/bnt-sandbox-test/serviceAccounts/bnt-dev-llm@bnt-sandbox-test.iam.gserviceaccount.com"
      email = "bnt-dev-llm@bnt-sandbox-test.iam.gserviceaccount.com"
    }
  }
}

variables {
  project_id            = "bnt-sandbox-test"
  env                   = "dev"
  zone                  = "us-central1-a"
  subnetwork            = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"
  kms_key               = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gke"
  apply_service_account = "bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com"

  token_kms_key   = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/secrets"
  firewall_policy = "bnt-dev-net-fw-policy"
  client_cidrs    = ["10.10.64.0/18"]
  token_readers   = { app = "serviceAccount:bnt-dev-app@bnt-sandbox-test.iam.gserviceaccount.com" }

  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "sin_ip_publica" {
  command = plan

  assert {
    condition     = length(google_compute_instance.this.network_interface) == 1 && length(google_compute_instance.this.network_interface[0].access_config) == 0
    error_message = "La VM no debe tener IP pública (regla 1)."
  }

  assert {
    condition     = google_compute_instance.this.network_interface[0].subnetwork == var.subnetwork
    error_message = "La VM debe vivir en la subred indicada."
  }

  assert {
    condition     = google_compute_instance.this.can_ip_forward == false
    error_message = "La VM no debe reenviar tráfico."
  }
}

run "disco_cifrado_con_llave_propia" {
  command = plan

  assert {
    condition     = google_compute_instance.this.boot_disk[0].kms_key_self_link == var.kms_key
    error_message = "El disco debe cifrarse con la llave propia (regla 4)."
  }

  assert {
    condition     = google_compute_instance.this.boot_disk[0].initialize_params[0].size == 50
    error_message = "Por defecto el disco es de 50 GB (cabe en la cuota de SSD del sandbox)."
  }
}

run "vm_protegida" {
  command = plan

  assert {
    condition     = google_compute_instance.this.shielded_instance_config[0].enable_secure_boot && google_compute_instance.this.shielded_instance_config[0].enable_vtpm && google_compute_instance.this.shielded_instance_config[0].enable_integrity_monitoring
    error_message = "La VM debe ser Shielded VM completa."
  }

  assert {
    condition     = google_compute_instance.this.metadata["block-project-ssh-keys"] == "TRUE" && google_compute_instance.this.metadata["enable-oslogin"] == "TRUE" && google_compute_instance.this.metadata["serial-port-enable"] == "FALSE"
    error_message = "SSH solo con OS Login (IAM), sin llaves de proyecto ni puerto serie."
  }
}

run "cuenta_propia_con_minimo_privilegio" {
  command = plan

  assert {
    condition     = google_service_account.this.account_id == "bnt-dev-llm"
    error_message = "La VM debe usar su propia cuenta, no la de Compute por defecto."
  }

  assert {
    condition     = toset(keys(google_project_iam_member.this)) == toset(["roles/logging.logWriter", "roles/monitoring.metricWriter"])
    error_message = "La cuenta de la VM solo debe poder escribir logs y métricas."
  }
}

run "nombre_y_etiquetas" {
  command = plan

  assert {
    condition     = google_compute_instance.this.name == "bnt-dev-app-llm" && google_compute_instance.this.machine_type == "e2-standard-8"
    error_message = "La VM debe seguir la convención de nombres y el tamaño por defecto."
  }

  assert {
    condition     = google_compute_instance.this.labels["managed_by"] == "terraform" && google_compute_instance.this.labels["env"] == "dev"
    error_message = "La VM debe llevar las etiquetas obligatorias."
  }
}

run "arranque_instala_version_fijada_y_modelo" {
  command = plan

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "v0.40.17/ollama-linux-amd64.tar.zst")
    error_message = "El arranque debe descargar la versión fijada de Ollama."
  }

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "1df9d6228bac5a22e420b242708c0d10e5b886db97bab99d446a41760f4e79af") && strcontains(google_compute_instance.this.metadata_startup_script, "sha256sum -c")
    error_message = "El arranque debe verificar el checksum antes de instalar."
  }

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "ollama pull \"llama3.2:3b\"")
    error_message = "El arranque debe descargar el modelo indicado."
  }

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "map_hash_bucket_size 128;")
    error_message = "Sin map_hash_bucket_size nginx rechaza la línea del token (\"Bearer <token>\" no cabe en 64 bytes)."
  }

  assert {
    # \b: "| sha256sum" no cuenta, "| sh" y "| bash" sí.
    condition     = !can(regex("\\|\\s*(sh|bash)\\b", google_compute_instance.this.metadata_startup_script))
    error_message = "Nunca se ejecuta un script descargado de internet."
  }
}

run "sin_gpu_por_defecto" {
  command = plan

  assert {
    condition     = length(google_compute_instance.this.guest_accelerator) == 0 && google_compute_instance.this.scheduling[0].on_host_maintenance == "MIGRATE"
    error_message = "Sin GPU la VM debe migrar en vivo durante el mantenimiento."
  }
}

run "con_gpu" {
  command = plan

  variables {
    machine_type = "g2-standard-8"
    gpu_type     = "nvidia-l4"
    gpu_count    = 1
  }

  assert {
    condition     = google_compute_instance.this.guest_accelerator[0].count == 1 && endswith(google_compute_instance.this.guest_accelerator[0].type, "nvidia-l4")
    error_message = "La VM debe llevar la GPU indicada."
  }

  assert {
    condition     = google_compute_instance.this.scheduling[0].on_host_maintenance == "TERMINATE"
    error_message = "Las VM con GPU no pueden migrar en vivo."
  }
}

run "falla_gpu_en_maquina_sin_soporte" {
  command = plan

  variables {
    gpu_type  = "nvidia-l4"
    gpu_count = 1
  }

  expect_failures = [var.gpu_count]
}

run "falla_gpu_sin_tipo" {
  command = plan

  variables {
    machine_type = "g2-standard-8"
    gpu_count    = 1
  }

  expect_failures = [var.gpu_count]
}

run "falla_con_zona_no_permitida" {
  command = plan

  variables {
    zone = "europe-west1-b"
  }

  expect_failures = [var.zone]
}

run "falla_con_checksum_invalido" {
  command = plan

  variables {
    ollama_sha256 = "abc123"
  }

  expect_failures = [var.ollama_sha256]
}

run "falla_con_modelo_invalido" {
  command = plan

  variables {
    model = "llama3; rm -rf /"
  }

  expect_failures = [var.model]
}

run "falla_con_llave_invalida" {
  command = plan

  variables {
    kms_key = "gke"
  }

  expect_failures = [var.kms_key]
}

# --- Token de acceso (nginx delante de Ollama) ---

run "token_en_secret_manager_con_cmek" {
  command = plan

  assert {
    condition     = google_secret_manager_secret.token.secret_id == "bnt-dev-llm-token"
    error_message = "El token va en el secreto bnt-dev-llm-token."
  }

  assert {
    condition = (
      length(google_secret_manager_secret.token.replication[0].user_managed[0].replicas) == 1 &&
      one(google_secret_manager_secret.token.replication[0].user_managed[0].replicas).location == "us-central1" &&
      one(google_secret_manager_secret.token.replication[0].user_managed[0].replicas).customer_managed_encryption[0].kms_key_name == var.token_kms_key
    )
    error_message = "El secreto se replica solo en la región de la VM y se cifra con la llave secrets (regla 4 y 5)."
  }

  assert {
    condition     = google_secret_manager_secret.token.labels["managed_by"] == "terraform" && google_secret_manager_secret.token.labels["env"] == "dev"
    error_message = "El secreto lleva las etiquetas obligatorias."
  }

  assert {
    condition     = random_password.token.length >= 32 && random_password.token.special == false
    error_message = "El token debe ser largo y solo alfanumérico (va dentro de la configuración de nginx)."
  }
}

run "token_se_guarda_en_el_secreto_y_no_en_el_arranque" {
  # apply con el proveedor simulado: el valor de random_password ya se conoce.
  command = apply

  assert {
    condition     = google_secret_manager_secret_version.token.secret == google_secret_manager_secret.token.id && google_secret_manager_secret_version.token.secret_data == random_password.token.result
    error_message = "La versión del secreto debe guardar el token generado."
  }

  assert {
    condition     = !strcontains(google_compute_instance.this.metadata_startup_script, random_password.token.result)
    error_message = "El token nunca va en los metadatos de la VM: la VM lo lee de Secret Manager al arrancar."
  }

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "SECRETO=\"projects/bnt-sandbox-test/secrets/bnt-dev-llm-token\"") && strcontains(google_compute_instance.this.metadata_startup_script, "$SECRETO/versions/latest:access")
    error_message = "El arranque debe leer el token de su secreto."
  }
}

run "nginx_exige_token_y_ollama_solo_en_loopback" {
  command = plan

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "OLLAMA_PORT=\"11435\"") && strcontains(google_compute_instance.this.metadata_startup_script, "Environment=OLLAMA_HOST=127.0.0.1:$OLLAMA_PORT") && !strcontains(google_compute_instance.this.metadata_startup_script, "0.0.0.0")
    error_message = "Ollama solo debe escuchar en 127.0.0.1."
  }

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "apt-get install -y -q nginx") && strcontains(google_compute_instance.this.metadata_startup_script, "PORT=\"11434\"") && strcontains(google_compute_instance.this.metadata_startup_script, "listen $PORT default_server")
    error_message = "nginx debe instalarse con apt y escuchar en el puerto expuesto."
  }

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "\"Bearer $LLM_TOKEN\" 1;") && strcontains(google_compute_instance.this.metadata_startup_script, "return 401")
    error_message = "nginx debe rechazar con 401 lo que no traiga Authorization: Bearer <token>."
  }

  assert {
    condition     = strcontains(google_compute_instance.this.metadata_startup_script, "rm -f /etc/nginx/sites-enabled/default")
    error_message = "El sitio por defecto de nginx (puerto 80) no debe quedar abierto."
  }

  assert {
    condition     = output.endpoint == "http://${google_compute_instance.this.network_interface[0].network_ip}:11434"
    error_message = "El puerto expuesto sigue siendo 11434."
  }
}

run "firewall_solo_desde_pods" {
  command = apply

  assert {
    condition     = google_compute_network_firewall_policy_rule.allow_clients.match[0].src_ip_ranges == tolist(["10.10.64.0/18"])
    error_message = "Al puerto solo se entra desde el rango de pods de dev."
  }

  assert {
    condition = (
      google_compute_network_firewall_policy_rule.allow_clients.action == "allow" &&
      google_compute_network_firewall_policy_rule.allow_clients.direction == "INGRESS" &&
      length(google_compute_network_firewall_policy_rule.allow_clients.match[0].layer4_configs) == 1 &&
      google_compute_network_firewall_policy_rule.allow_clients.match[0].layer4_configs[0].ip_protocol == "tcp" &&
      google_compute_network_firewall_policy_rule.allow_clients.match[0].layer4_configs[0].ports == tolist(["11434"])
    )
    error_message = "La regla permite solo tcp:11434."
  }

  assert {
    condition = (
      google_compute_network_firewall_policy_rule.deny_others.action == "deny" &&
      google_compute_network_firewall_policy_rule.deny_others.match[0].src_ip_ranges == tolist(["0.0.0.0/0"]) &&
      toset(google_compute_network_firewall_policy_rule.deny_others.match[0].layer4_configs[0].ports) == toset(["11434", "11435"])
    )
    error_message = "Todo lo demás se niega en el puerto de nginx y en el de Ollama."
  }

  assert {
    # allow-internal de la política de dev tiene prioridad 2000: las dos reglas
    # deben evaluarse antes, la de permitir primero.
    condition = (
      google_compute_network_firewall_policy_rule.allow_clients.priority < google_compute_network_firewall_policy_rule.deny_others.priority &&
      google_compute_network_firewall_policy_rule.deny_others.priority < 2000 &&
      google_compute_network_firewall_policy_rule.allow_clients.priority > 1100
    )
    error_message = "allow < deny < 2000 (allow-internal), y después de IAP y sondas."
  }

  assert {
    condition = (
      google_compute_network_firewall_policy_rule.allow_clients.target_service_accounts == tolist([google_service_account.this.email]) &&
      google_compute_network_firewall_policy_rule.deny_others.target_service_accounts == tolist([google_service_account.this.email])
    )
    error_message = "Las dos reglas aplican solo a la VM (por su cuenta de servicio)."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.allow_clients.firewall_policy == var.firewall_policy && google_compute_network_firewall_policy_rule.allow_clients.enable_logging && google_compute_network_firewall_policy_rule.deny_others.enable_logging
    error_message = "Las reglas van en la política del entorno y con registro."
  }
}

run "permiso_solo_sobre_el_secreto" {
  command = apply

  assert {
    condition     = toset(keys(google_secret_manager_secret_iam_member.token)) == toset(["vm", "app"])
    error_message = "Solo la VM y los lectores indicados pueden leer el token."
  }

  assert {
    condition     = alltrue([for m in values(google_secret_manager_secret_iam_member.token) : m.role == "roles/secretmanager.secretAccessor" && m.secret_id == google_secret_manager_secret.token.id])
    error_message = "El permiso es secretAccessor sobre ese secreto, nunca sobre el proyecto."
  }

  assert {
    condition     = google_secret_manager_secret_iam_member.token["vm"].member == "serviceAccount:${google_service_account.this.email}" && google_secret_manager_secret_iam_member.token["app"].member == var.token_readers["app"]
    error_message = "Los miembros deben ser la cuenta de la VM y la de la app."
  }

  assert {
    condition     = !contains(keys(google_project_iam_member.this), "roles/secretmanager.secretAccessor")
    error_message = "La cuenta de la VM no debe leer todos los secretos del proyecto."
  }
}

run "falla_sin_rango_de_clientes" {
  command = plan

  variables {
    client_cidrs = []
  }

  expect_failures = [var.client_cidrs]
}

run "falla_si_se_abre_a_internet" {
  command = plan

  variables {
    client_cidrs = ["0.0.0.0/0"]
  }

  expect_failures = [var.client_cidrs]
}

run "falla_con_lector_que_no_es_cuenta_de_servicio" {
  command = plan

  variables {
    token_readers = { persona = "user:alguien@example.com" }
  }

  expect_failures = [var.token_readers]
}

run "falla_con_llave_del_token_invalida" {
  command = plan

  variables {
    token_kms_key = "secrets"
  }

  expect_failures = [var.token_kms_key]
}

# CIS 1.6 y 1.8: la cuenta de apply recibe Service Account User solo sobre la
# cuenta de la VM, no sobre todo el proyecto.
run "service_account_user_solo_sobre_la_cuenta_de_la_vm" {
  command = plan

  assert {
    condition     = google_service_account_iam_member.apply_act_as.role == "roles/iam.serviceAccountUser"
    error_message = "La cuenta de apply debe recibir Service Account User sobre la cuenta de la VM."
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
