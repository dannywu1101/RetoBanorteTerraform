locals {
  # bnt-<carpeta>-<función>-<nn>; sequence = null omite el sufijo.
  project_id = var.sequence == null ? "bnt-${var.folder_key}-${var.function}" : format("bnt-%s-%s-%02d", var.folder_key, var.function, var.sequence)
}

resource "google_project" "this" {
  #checkov:skip=CKV2_GCP_5: los logs de auditoría (ADMIN_READ, DATA_READ, DATA_WRITE) se configuran para toda la organización en 1-org (google_organization_iam_audit_config) y los proyectos los heredan; repetirlos por proyecto duplicaría la configuración.
  name       = local.project_id
  project_id = local.project_id
  folder_id  = var.folder_id

  billing_account = var.billing_account

  # Sin red default: la red la crean los módulos de 3-networks.
  auto_create_network = false
  deletion_policy     = var.deletion_policy

  labels = var.labels
}

resource "google_project_service" "this" {
  for_each = var.apis

  project = google_project.this.project_id
  service = each.value

  # Deshabilitar una API al destruir puede tirar recursos de otros módulos.
  disable_on_destroy = false
}

# Deshabilita la cuenta de servicio por defecto de Compute Engine (CIS GCP 4.1),
# igual que stages/2-security/default-accounts.tf. No la borra; con REVERT,
# quitar este recurso la vuelve a habilitar. Va después de las APIs porque la
# cuenta solo existe cuando se habilita Compute Engine.
resource "google_project_default_service_accounts" "this" {
  project        = google_project.this.project_id
  action         = "DISABLE"
  restore_policy = "REVERT"

  depends_on = [google_project_service.this]
}

# Adjunta el proyecto como proyecto de servicio de una Shared VPC.
resource "google_compute_shared_vpc_service_project" "this" {
  count = var.shared_vpc_host_project == null ? 0 : 1

  host_project    = var.shared_vpc_host_project
  service_project = google_project.this.project_id

  depends_on = [google_project_service.this]
}
