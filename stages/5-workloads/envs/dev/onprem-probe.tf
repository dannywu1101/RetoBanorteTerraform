# Sonda hacia la oficina simulada (solo con onprem_probe_enabled = true).
# Cierra el criterio "una VM alcanza un host on-prem por IP privada y resuelve
# su DNS" desde dev: al arrancar resuelve host.oficina.bnt.internal con el DNS
# normal de la VM, hace ping y HTTP a 192.168.0.10 y comprueba un NXDOMAIN, y
# escribe el resultado en la consola serie con el marcador PRUEBA-ONPREM.
#
# Necesita la oficina simulada encendida en 3-networks/shared
# (enable_onprem_simulation = true) y 3-networks/dev reaplicado después, para
# que exista la zona de peering de oficina.bnt.internal.
#
# Mismo endurecimiento que el servidor LLM. Disco pd-standard: el SSD del
# sandbox casi no tiene cuota. Reusa la llave gke de dev para el disco.

locals {
  # Deben coincidir con envs/shared/onprem-sim-hosts.tf.
  onprem_probe_domain = "oficina.bnt.internal"
  onprem_probe_ip     = "192.168.0.10"
  onprem_probe_body   = "hola desde la oficina simulada"
}

resource "google_service_account" "onprem_probe" {
  count = var.onprem_probe_enabled ? 1 : 0

  project      = local.project_id
  account_id   = "bnt-${local.env}-onprem-probe"
  display_name = "Sonda hacia la oficina simulada de ${local.env}"
}

resource "google_project_iam_member" "onprem_probe_logging" {
  count = var.onprem_probe_enabled ? 1 : 0

  project = local.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.onprem_probe[0].email}"
}

# CIS 1.6 y 1.8: la cuenta de apply actúa como la de la sonda solo sobre esa cuenta.
resource "google_service_account_iam_member" "onprem_probe_apply_act_as" {
  count = var.onprem_probe_enabled ? 1 : 0

  service_account_id = google_service_account.onprem_probe[0].name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${local.apply_sa}"
}

resource "google_compute_instance" "onprem_probe" {
  count = var.onprem_probe_enabled ? 1 : 0

  project      = local.project_id
  name         = "bnt-${local.env}-app-onprem-probe"
  zone         = "${local.region}-a"
  machine_type = "e2-micro"
  labels       = local.labels

  can_ip_forward            = false
  allow_stopping_for_update = true

  boot_disk {
    kms_key_self_link = local.keys["gke"]

    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 10
      type  = "pd-standard"
    }
  }

  # Sin bloque access_config: la VM no tiene IP pública (regla 1).
  network_interface {
    subnetwork = local.network.subnets["usc1"].self_link
  }

  service_account {
    email  = google_service_account.onprem_probe[0].email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    serial-port-enable     = "FALSE"
  }

  metadata_startup_script = templatefile("${path.module}/templates/onprem_probe.sh.tftpl", {
    domain      = local.onprem_probe_domain
    host_ip     = local.onprem_probe_ip
    body        = local.onprem_probe_body
    interval    = 15
    max_minutes = 20
  })

  depends_on = [google_service_account_iam_member.onprem_probe_apply_act_as]
}
