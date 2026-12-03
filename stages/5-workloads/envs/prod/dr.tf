# Clúster de DR de prod en us-east4 (ADR 0009, runbook conmutacion-dr.md).
# Es el sitio donde se levanta la aplicación si us-central1 no responde: mismo
# módulo gke que el clúster principal, en la subred de DR y con la llave de
# esa región (los datos cifrados no dependen de un keyring de us-central1).
#
# Cuesta mientras existe y ocupa cuota (12 vCPU para todo el proyecto, compartidos;
# el SSD es por región: 250 GB en us-east4, aparte de los de us-central1), por
# eso dr_cluster_enabled es false por defecto. Se enciende para el simulacro de
# DR con un PR que cambie ese valor (o con -var en un simulacro local) y se
# vuelve a apagar al terminar.
#
# Lo que NO hace falta repetir:
#   - Workload Identity: el pool es uno por proyecto (<proyecto>.svc.id.goog),
#     así que el permiso de main.tf (app/app -> bnt-prod-app) ya vale para los
#     pods del clúster de DR. No se añade otro miembro.
#   - Binary Authorization: la política es del proyecto y el clúster de DR no
#     está en la lista de excepciones de 2-security: bloquea sin firma.
#
# Lo que falta para que la aplicación corra aquí está en el PR que creó este
# archivo y en el runbook: GitOps (Config Sync no se conecta todavía), las
# imágenes (los repositorios viven en us-central1) y la base promovida.

locals {
  dr_region = "us-east4"
  dr_keys   = local.security.kms_keys["${local.env}-use4"]
  dr_subnet = local.network.subnets["use4"]

  # Rangos que el clúster necesita en la subred de DR (los reserva 3-networks/prod).
  dr_missing_ranges = setsubtract(["gke-pods", "gke-services"], try(local.dr_subnet.secondary_range_names, []))
}

module "gke_dr" {
  source = "../../../../modules/gke"
  count  = var.dr_cluster_enabled ? 1 : 0

  apply_service_account = local.apply_sa

  project_id  = local.project_id
  env         = local.env
  name_suffix = "dr"
  region      = local.dr_region

  network_self_link  = local.network.network_self_link
  subnet_self_link   = local.dr_subnet.self_link
  encrypt_boot_disks = var.gke_boot_disk_cmek_enabled
  secrets_kms_key    = local.dr_keys["gke"]

  master_authorized_cidrs = var.master_authorized_cidrs
  deletion_protection     = var.deletion_protection
  labels                  = local.labels

  dns_endpoint_external_access = var.dns_endpoint_external_access
}
