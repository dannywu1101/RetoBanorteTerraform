# 2-security: llaves propias (CMEK) para los datos de cada entorno y el
# secreto de la VPN (CLAUDE.md §3.5 y regla 4).
#
#   apis.tf     APIs de Cloud SQL y GKE (para que existan sus service agents)
#   agents.tf   service agents de Google que cifran con las llaves
#   main.tf     keyrings y llaves por entorno y región
#   secrets.tf  secreto de la clave de la HA VPN
#   binauthz.tf Binary Authorization: solo imágenes firmadas en GKE
#   registry.tf repositorio de imágenes y cuenta que las construye y firma
#   default-accounts.tf cuentas de servicio por defecto, deshabilitadas
#
# VPC Service Controls (perímetro de prod) NO está aquí: necesita una
# organización de GCP y en sandbox no hay (ADR 0008).
#
# OJO: las llaves de KMS no se pueden borrar nunca. Esta etapa no se destruye
# tras las demos, igual que 0-bootstrap.

data "google_project" "this" {
  project_id = var.project_id
}

locals {
  base_labels = {
    app         = var.app
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "terraform"
  }

  # Qué agente usa cada llave de datos. Los alias (cloud_sql, storage, …) son
  # fijos para que el plan funcione aunque el email del agente no se conozca.
  data_keys = {
    sql     = { cloud_sql = local.agents.cloud_sql }                     # Cloud SQL
    gcs     = { storage = local.agents.storage }                         # Cloud Storage
    gke     = { gke = local.agents.gke, compute = local.agents.compute } # secretos de GKE y discos de los nodos
    secrets = { secret_manager = local.agents.secret_manager }           # Secret Manager
    redis   = { redis = local.agents.redis }                             # Memorystore
    run     = { cloud_run = local.agents.cloud_run }                     # imágenes de Cloud Run
  }

  # Backup and DR respalda Cloud SQL de prod con la llave de la instancia, así
  # que su agente necesita cryptoKeyEncrypterDecrypter sobre la llave sql de
  # prod-usc1 (sin eso la asociación falla). Solo esa llave: dev y qa no usan
  # Backup and DR, y prod-use4 no tiene asociación (al promover la réplica,
  # ver docs/runbooks/conmutacion-dr.md). Fuente:
  # https://docs.cloud.google.com/backup-disaster-recovery/docs/cloud-console/sql/csql-backup
  prod_usc1_keys = merge(local.data_keys, {
    sql = merge(local.data_keys.sql, { backup_dr = local.agents.backup_dr })
  })

  # Un keyring por entorno y región. prod tiene uno en us-east4 porque la
  # réplica de DR necesita una llave en su misma región. common guarda solo la
  # llave del secreto de la VPN (que pertenece al hub), en las dos regiones
  # donde se replica el secreto.
  keyrings = {
    dev-usc1 = {
      env      = "dev"
      alias    = "usc1"
      location = "us-central1"
      keys = merge(local.data_keys, {
        filestore = { filestore = "serviceAccount:service-${local.project_number}@cloud-filer.iam.gserviceaccount.com" }
      })
    }
    qa-usc1   = { env = "qa", alias = "usc1", location = "us-central1", keys = local.data_keys }
    prod-usc1 = { env = "prod", alias = "usc1", location = "us-central1", keys = local.prod_usc1_keys }
    prod-use4 = { env = "prod", alias = "use4", location = "us-east4", keys = local.data_keys }
    # common-usc1 también cifra el bucket de logs centralizado (6-observability)
    # y el repositorio de imágenes (registry.tf).
    common-usc1 = { env = "common", alias = "usc1", location = "us-central1", keys = { secrets = local.data_keys.secrets, gcs = local.data_keys.gcs, ar = { artifact_registry = local.agents.artifact_registry } } }
    common-use4 = { env = "common", alias = "use4", location = "us-east4", keys = { secrets = local.data_keys.secrets } }
  }
}

module "kms" {
  source   = "../../modules/kms"
  for_each = local.keyrings

  project_id   = var.project_id
  keyring_name = "bnt-${each.value.env}-sec-${each.value.alias}-kr"
  location     = each.value.location
  keys         = each.value.keys
  labels       = merge(local.base_labels, { env = each.value.env })

  depends_on = [
    google_project_service.this,
    # El agente de Artifact Registry no existe hasta crearlo; sin esto fallaría
    # el permiso sobre la llave ar.
    google_project_service_identity.artifact_registry,
    # Igual para los agentes de Memorystore y Cloud Run.
    google_project_service_identity.redis,
    google_project_service_identity.cloud_run,
    google_project_service_identity.filestore,
    # Y para el agente de Backup and DR (llave sql de prod-usc1).
    google_project_service_identity.backup_dr,
  ]
}
