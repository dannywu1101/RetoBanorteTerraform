# 0-bootstrap ya habilita cloudkms, compute y secretmanager. Aquí se agregan
# las APIs cuyos service agents necesitan permiso sobre las llaves.
resource "google_project_service" "this" {
  for_each = toset([
    "container.googleapis.com", # GKE (sprint 6)
    "sqladmin.googleapis.com",  # Cloud SQL (sprint 7)
    # Binary Authorization: política y attestor, y las notas con las firmas.
    "binaryauthorization.googleapis.com",
    "containeranalysis.googleapis.com",
    "artifactregistry.googleapis.com", # repositorio de imágenes
    # GitOps (ADR 0014): fleet y Config Sync.
    "gkehub.googleapis.com",
    "anthosconfigmanagement.googleapis.com",
    # Cloud Asset Inventory: comparar lo que existe en el proyecto contra el
    # estado de Terraform (objetivo 2: cero recursos creados a mano).
    "cloudasset.googleapis.com",
    # Fase 3: Memorystore y Cloud Run (para que existan sus service agents).
    "redis.googleapis.com",
    "run.googleapis.com",
    "file.googleapis.com", # Filestore privado de dev
    # Backup and DR para Cloud SQL de prod (módulo backup-dr, ADR 0023).
    "backupdr.googleapis.com",
  ])

  project = var.project_id
  service = each.value

  disable_on_destroy         = false
  disable_dependent_services = false
}
