# Servidor de modelos de lenguaje (LLM) dentro de la red privada: una VM con
# Ollama que sirve un modelo abierto por HTTP en el puerto 11434.
#
#   - Sin IP pública: sale a internet solo por el Cloud NAT del spoke, para
#     descargar Ollama y el modelo.
#   - Disco cifrado con llave propia (CMEK) y Shielded VM.
#   - Cuenta de servicio propia, sin llaves y sin acceso a datos.
#   - No crea reglas de firewall: la política del entorno (modules/firewall) ya
#     permite el tráfico interno del entorno y el SSH desde IAP, y niega a los
#     demás entornos.
#
# La API de Ollama no pide autenticación: quien alcanza el puerto puede usar el
# modelo. Por eso solo es alcanzable desde la red del propio entorno.

locals {
  name = "bnt-${var.env}-app-llm"
  port = 11434

  has_gpu = var.gpu_count > 0
}

resource "google_service_account" "this" {
  project      = var.project_id
  account_id   = "bnt-${var.env}-llm"
  display_name = "Servidor LLM de ${var.env}"
}

resource "google_project_iam_member" "this" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
  ])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.this.email}"
}

# CIS 1.6 y 1.8: la VM corre con la cuenta propia.
# Para eso la cuenta de apply debe poder actuar como la cuenta de la VM: se
# le da solo sobre esa cuenta, no sobre el proyecto (0-bootstrap ya no da
# roles/iam.serviceAccountUser de proyecto).
resource "google_service_account_iam_member" "apply_act_as" {
  service_account_id = google_service_account.this.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${var.apply_service_account}"
}

resource "google_compute_instance" "this" {
  project      = var.project_id
  name         = local.name
  zone         = var.zone
  machine_type = var.machine_type
  labels       = var.labels

  can_ip_forward            = false
  allow_stopping_for_update = true

  boot_disk {
    kms_key_self_link = var.kms_key

    initialize_params {
      image = var.boot_image
      size  = var.disk_size_gb
      type  = "pd-balanced"
    }
  }

  # Sin bloque access_config: la VM no tiene IP pública (regla 1).
  network_interface {
    subnetwork = var.subnetwork
  }

  service_account {
    email  = google_service_account.this.email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  dynamic "guest_accelerator" {
    for_each = local.has_gpu ? [1] : []

    content {
      type  = var.gpu_type
      count = var.gpu_count
    }
  }

  scheduling {
    automatic_restart = true
    # Una VM con GPU no puede migrar en vivo.
    on_host_maintenance = local.has_gpu ? "TERMINATE" : "MIGRATE"
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    serial-port-enable     = "FALSE"
  }

  # Cambiar la versión o el modelo recrea la VM: arranca limpia.
  metadata_startup_script = templatefile("${path.module}/templates/startup.sh.tftpl", {
    ollama_version = var.ollama_version
    ollama_sha256  = var.ollama_sha256
    model          = var.model
    port           = local.port
  })

  depends_on = [google_service_account_iam_member.apply_act_as]
}
