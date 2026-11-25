# Pruebas del módulo llm-server. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  project_id            = "bnt-sandbox-test"
  env                   = "dev"
  zone                  = "us-central1-a"
  subnetwork            = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-dev-net-spoke-usc1-snet"
  kms_key               = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/gke"
  apply_service_account = "bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com"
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
