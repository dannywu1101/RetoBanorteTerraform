# Hosts de la oficina simulada (solo con enable_onprem_simulation = true).
# Cierran el criterio de aceptación "una VM alcanza un host on-prem por IP
# privada y resuelve su DNS":
#   - bnt-sim-onprem-dns  (192.168.0.53): DNS autoritativo de oficina.bnt.internal.
#   - bnt-sim-onprem-host (192.168.0.10): HTTP con un cuerpo fijo.
# Ambos viven bajo el mismo interruptor que la VPC simulada: un PR enciende o
# apaga todo y Terraform borra las VMs antes que la subred.
#
# EXCEPCIÓN DE PRUEBA: la oficina real no está en GCP, así que estas VMs no
# deberían existir en producción. Para cifrar sus discos con CMEK se reusa la
# llave gke de dev (2-security ya le da permiso al agente de Compute Engine; las
# llaves de common no tienen una para Compute y 2-security no se toca aquí).
# Es un accesorio de pruebas, no una decisión de diseño.

locals {
  # Una sola fuente de verdad para las IPs: las usan las VMs, el reenvío del hub
  # y los registros del DNS simulado.
  sim_dns_ip  = cidrhost(var.sim_subnet_cidr, 53)
  sim_host_ip = cidrhost(var.sim_subnet_cidr, 10)
  sim_zone    = "${local.sim_region}-a"

  sim_http_body = "hola desde la oficina simulada" # debe coincidir con la sonda de dev (envs/dev/onprem-probe.tf)

  # Dominio y servidores que reenvía el hub: los reales si se definieron; si no,
  # los de la oficina simulada (cuando está encendida).
  effective_dns_domain  = var.onprem_dns_domain != null ? var.onprem_dns_domain : (local.sim_enabled ? var.sim_dns_domain : null)
  effective_dns_servers = var.onprem_dns_domain != null ? var.onprem_dns_servers : (local.sim_enabled ? [local.sim_dns_ip] : [])

  sim_hosts = {
    dns = {
      name = "${local.sim_prefix}-dns"
      ip   = local.sim_dns_ip
      script = templatefile("${path.module}/templates/oficina_vm.sh.tftpl", {
        script_b64  = filebase64("${path.module}/templates/dns_oficina.py")
        script_name = "dns_oficina.py"
        unit        = "dns-oficina"
        marker      = "DNS-OFICINA"
        description = "DNS autoritativo de la oficina simulada"
        args        = "--bind ${local.sim_dns_ip} --zona ${trimsuffix(var.sim_dns_domain, ".")} --registro host=${local.sim_host_ip} --registro dns=${local.sim_dns_ip}"
      })
    }
    host = {
      name = "${local.sim_prefix}-host"
      ip   = local.sim_host_ip
      script = templatefile("${path.module}/templates/oficina_vm.sh.tftpl", {
        script_b64  = filebase64("${path.module}/templates/http_oficina.py")
        script_name = "http_oficina.py"
        unit        = "http-oficina"
        marker      = "HOST-OFICINA"
        description = "Host HTTP de prueba de la oficina simulada"
        args        = "--bind ${local.sim_host_ip} --puerto 80 --cuerpo \"${local.sim_http_body}\""
      })
    }
  }
}

# Solo con la simulación encendida se lee el estado de 2-security y 0-bootstrap;
# con ella apagada no se lee nada nuevo.
data "terraform_remote_state" "security" {
  count   = local.sim_enabled ? 1 : 0
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "2-security"
  }
}

data "terraform_remote_state" "bootstrap" {
  count   = local.sim_enabled ? 1 : 0
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "0-bootstrap"
  }
}

# Una cuenta para las dos VMs, sin llaves y sin más permiso que escribir logs.
resource "google_service_account" "sim_vm" {
  count = local.sim_enabled ? 1 : 0

  project      = var.hub_project_id
  account_id   = "${local.sim_prefix}-vm"
  display_name = "VMs de la oficina simulada"
}

resource "google_project_iam_member" "sim_vm_logging" {
  count = local.sim_enabled ? 1 : 0

  project = var.hub_project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.sim_vm[0].email}"
}

# CIS 1.6 y 1.8: la cuenta de apply actúa como la de las VMs solo sobre esa
# cuenta, no sobre el proyecto.
resource "google_service_account_iam_member" "sim_apply_act_as" {
  count = local.sim_enabled ? 1 : 0

  service_account_id = google_service_account.sim_vm[0].name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${data.terraform_remote_state.bootstrap[0].outputs.apply_service_account}"
}

resource "google_compute_instance" "sim" {
  for_each = local.sim_enabled ? local.sim_hosts : {}

  project      = var.hub_project_id
  name         = each.value.name
  zone         = local.sim_zone
  machine_type = var.sim_machine_type
  labels       = merge(local.labels, { env = "sim" })

  can_ip_forward            = false
  allow_stopping_for_update = true

  boot_disk {
    kms_key_self_link = data.terraform_remote_state.security[0].outputs.kms_keys["dev-usc1"]["gke"]

    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 10
      # pd-standard: el SSD del sandbox casi no tiene cuota (pd-balanced cuenta como SSD).
      type = "pd-standard"
    }
  }

  # Sin bloque access_config: la VM no tiene IP pública (regla 1).
  network_interface {
    subnetwork = google_compute_subnetwork.sim[0].id
    network_ip = each.value.ip
  }

  service_account {
    email  = google_service_account.sim_vm[0].email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  # serial-port-enable controla el acceso interactivo; la salida de la consola
  # serie (marcadores DNS-OFICINA y HOST-OFICINA) se lee igual con gcloud.
  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    serial-port-enable     = "FALSE"
  }

  metadata_startup_script = each.value.script

  # La cuenta de apply debe poder actuar como la de la VM antes de crearla.
  depends_on = [google_service_account_iam_member.sim_apply_act_as]
}
