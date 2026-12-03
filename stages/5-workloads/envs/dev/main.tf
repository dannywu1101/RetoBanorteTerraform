# 5-workloads / dev: cómputo y datos del entorno de desarrollo.
#   - GKE Autopilot privado en la subred de dev
#   - Cloud SQL PostgreSQL con IP privada, sin HA (dev)
#   - Bucket de datos con CMEK
#   - Cuenta de la aplicación con Workload Identity y login IAM a la base
#
# Lee la red de 3-networks/dev y las llaves de 2-security desde el bucket.

locals {
  env    = "dev"
  region = "us-central1"

  network    = data.terraform_remote_state.network.outputs
  security   = data.terraform_remote_state.security.outputs
  apply_sa   = data.terraform_remote_state.bootstrap.outputs.apply_service_account
  project_id = local.network.project_id
  keys       = local.security.kms_keys["${local.env}-usc1"]

  labels = {
    env         = local.env
    app         = var.app
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "terraform"
  }

  # Cuenta de Kubernetes (namespace/nombre) que usará la aplicación.
  app_ksa = "app/app"
}

data "terraform_remote_state" "network" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "3-networks/${local.env}"
  }
}

data "terraform_remote_state" "security" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "2-security"
  }
}

# La cuenta de apply la crea 0-bootstrap. Se lee para darle Service Account
# User solo sobre las cuentas que crea esta raíz (CIS 1.6 y 1.8).
data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "0-bootstrap"
  }
}

data "google_project" "this" {
  project_id = local.project_id
}

module "gke" {
  source = "../../../../modules/gke"

  apply_service_account = local.apply_sa

  project_id              = local.project_id
  env                     = local.env
  region                  = local.region
  network_self_link       = local.network.network_self_link
  subnet_self_link        = local.network.subnets["usc1"].self_link
  encrypt_boot_disks      = var.gke_boot_disk_cmek_enabled
  secrets_kms_key         = local.keys["gke"]
  master_authorized_cidrs = var.master_authorized_cidrs

  dns_endpoint_external_access = var.deploy_from_pipeline
  deletion_protection          = var.deletion_protection
  labels                       = local.labels
}

# Identidad de la aplicación: los pods la obtienen con Workload Identity (sin
# llaves) y con ella entran a Cloud SQL (sin contraseña) y al bucket.
resource "google_service_account" "app" {
  project      = local.project_id
  account_id   = "bnt-${local.env}-app"
  display_name = "Aplicación de ${local.env}"
}

resource "google_project_iam_member" "app" {
  for_each = toset([
    "roles/cloudsql.client",       # conectarse con el Cloud SQL Auth Proxy
    "roles/cloudsql.instanceUser", # login IAM a la base
  ])

  project = local.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.app.email}"
}

# La cuenta de Kubernetes app/app actúa como esta cuenta de GCP. El pool de
# Workload Identity existe hasta que se crea el clúster.
resource "google_service_account_iam_member" "app_workload_identity" {
  service_account_id = google_service_account.app.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${module.gke.workload_identity_pool}[${local.app_ksa}]"
}

module "sql" {
  source = "../../../../modules/cloud-sql"

  project_id           = local.project_id
  env                  = local.env
  region               = local.region
  network_id           = local.network.network_id
  psa_connection       = local.network.psa_connection_peering
  kms_key              = local.keys["sql"]
  tier                 = var.sql_tier
  name_suffix          = var.dev_sql_name_suffix
  high_availability    = false
  iam_service_accounts = { app = google_service_account.app.email }
  deletion_protection  = var.deletion_protection
  labels               = local.labels
}

module "data" {
  source = "../../../../modules/storage"

  project_id    = local.project_id
  name          = "bnt-${local.env}-app-data-${data.google_project.this.number}"
  location      = local.region
  kms_key       = local.keys["gcs"]
  force_destroy = !var.deletion_protection
  labels        = local.labels
}

resource "google_storage_bucket_iam_member" "app_data" {
  bucket = module.data.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.app.email}"
}
