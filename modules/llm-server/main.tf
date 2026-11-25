# Servidor de modelos de lenguaje (LLM) dentro de la red privada: una VM con
# Ollama que sirve un modelo abierto por HTTP en el puerto 11434.
#
#   - Sin IP pública: sale a internet solo por el Cloud NAT del spoke, para
#     descargar Ollama y el modelo.
#   - Disco cifrado con llave propia (CMEK) y Shielded VM.
#   - Cuenta de servicio propia, sin llaves y sin acceso a datos; solo puede
#     leer su propio token.
#
# Acceso (ADR 0015, sección "Token de acceso"): Ollama no trae autenticación,
# así que escucha solo en 127.0.0.1 y nginx, en la misma VM, atiende el puerto
# 11434 y exige "Authorization: Bearer <token>". El token lo genera Terraform,
# se guarda en Secret Manager con CMEK y la VM lo lee al arrancar con su
# cuenta. Contra: el token queda en el estado de la raíz (como la clave de la
# VPN en el ADR 0005).
#
# Firewall: la política del entorno (modules/firewall) permite todo el tráfico
# interno del entorno con prioridad 2000. Este módulo agrega a esa política dos
# reglas que se evalúan antes y aplican solo a la cuenta de la VM: permitir el
# puerto desde client_cidrs y negarlo a todo lo demás.

locals {
  name = "bnt-${var.env}-app-llm"

  # us-central1-a -> us-central1 (la validación de zone garantiza el formato).
  region = regex("^(.+)-[a-f]$", var.zone)[0]

  # Se arma con datos conocidos al planear: el script de arranque lo lleva y
  # así el plan muestra el script completo.
  token_secret_id   = "bnt-${var.env}-llm-token"
  token_secret_name = "projects/${var.project_id}/secrets/${local.token_secret_id}"

  # nginx atiende el puerto expuesto; Ollama, solo en loopback, en otro.
  port        = 11434
  ollama_port = 11435

  # Entre las reglas base de la política (IAP 1000, sondas 1100) y
  # allow-internal (2000). La de permitir va primero.
  fw_allow_priority = 1500
  fw_deny_priority  = 1510

  has_gpu = var.gpu_count > 0
}

# --- Token de acceso ---

# Solo letras y dígitos: va dentro de la configuración de nginx.
resource "random_password" "token" {
  length  = 48
  special = false
}

resource "google_secret_manager_secret" "token" {
  project   = var.project_id
  secret_id = local.token_secret_id
  labels    = var.labels

  # Una sola réplica, en la región de la VM, cifrada con la llave del entorno.
  replication {
    user_managed {
      replicas {
        location = local.region
        customer_managed_encryption {
          kms_key_name = var.token_kms_key
        }
      }
    }
  }
}

resource "google_secret_manager_secret_version" "token" {
  secret      = google_secret_manager_secret.token.id
  secret_data = random_password.token.result
}

# Permiso solo sobre este secreto: la VM lo lee al arrancar y los lectores
# (la app de dev) para llamar al LLM.
resource "google_secret_manager_secret_iam_member" "token" {
  for_each = merge(var.token_readers, { vm = "serviceAccount:${google_service_account.this.email}" })

  project   = var.project_id
  secret_id = google_secret_manager_secret.token.id
  role      = "roles/secretmanager.secretAccessor"
  member    = each.value
}

# --- Firewall: el puerto solo desde client_cidrs ---

resource "google_compute_network_firewall_policy_rule" "allow_clients" {
  project         = var.project_id
  firewall_policy = var.firewall_policy
  rule_name       = "${local.name}-allow-clients"
  description     = "Servidor LLM: el puerto de nginx solo desde los rangos de clientes"
  priority        = local.fw_allow_priority
  direction       = "INGRESS"
  action          = "allow"
  enable_logging  = true

  target_service_accounts = [google_service_account.this.email]

  match {
    src_ip_ranges = var.client_cidrs

    layer4_configs {
      ip_protocol = "tcp"
      ports       = [tostring(local.port)]
    }
  }
}

resource "google_compute_network_firewall_policy_rule" "deny_others" {
  project         = var.project_id
  firewall_policy = var.firewall_policy
  rule_name       = "${local.name}-deny-others"
  description     = "Servidor LLM: niega el puerto de nginx y el de Ollama a todo lo demas"
  priority        = local.fw_deny_priority
  direction       = "INGRESS"
  action          = "deny"
  enable_logging  = true

  target_service_accounts = [google_service_account.this.email]

  match {
    src_ip_ranges = ["0.0.0.0/0"]

    layer4_configs {
      ip_protocol = "tcp"
      ports       = [tostring(local.port), tostring(local.ollama_port)]
    }
  }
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

  # Cambiar la versión o el modelo recrea la VM: arranca limpia. El script
  # lleva el nombre del secreto, nunca el token (los metadatos los lee quien
  # tenga compute.instances.get).
  metadata_startup_script = templatefile("${path.module}/templates/startup.sh.tftpl", {
    ollama_version = var.ollama_version
    ollama_sha256  = var.ollama_sha256
    model          = var.model
    port           = local.port
    ollama_port    = local.ollama_port
    token_secret   = local.token_secret_name
  })

  # Al arrancar, el token ya debe existir y la VM debe poder leerlo.
  depends_on = [
    google_secret_manager_secret_version.token,
    google_secret_manager_secret_iam_member.token,
    # CIS 1.6: la cuenta de apply debe poder actuar como la de la VM.
    google_service_account_iam_member.apply_act_as,
  ]
}
