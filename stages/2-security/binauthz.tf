# Binary Authorization (ADR 0011): la política es una sola por proyecto, por
# eso vive aquí y no en cada raíz de 5-workloads. La llave de firma va en el
# keyring common porque firma imágenes para todos los entornos.

locals {
  # Clústeres que NO bloquean. Todo lo que no esté aquí (qa, prod, DR) usa la
  # regla por defecto: sin firma no corre. dev solo registra en auditoría
  # porque todavía no hay pipeline que construya y firme imágenes.
  binauthz_cluster_rules = {
    "us-central1.bnt-dev-app-gke" = "DRYRUN"
  }
}

module "binary_authorization" {
  source = "../../modules/binary-authorization"

  project_id    = var.project_id
  keyring_id    = module.kms["common-usc1"].keyring_id
  cluster_rules = local.binauthz_cluster_rules
  signers       = var.image_signers
  labels        = merge(local.base_labels, { env = "common" })

  depends_on = [google_project_service.this]
}
