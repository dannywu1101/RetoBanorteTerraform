# Dos identidades para el pipeline, sin llaves JSON (regla 2):
#   - plan:  solo lectura; la usan los pull requests
#   - apply: puede cambiar la infraestructura; solo desde la rama principal
# Se autentican con Workload Identity Federation (wif.tf).

resource "google_service_account" "plan" {
  project      = var.project_id
  account_id   = "bnt-common-tf-plan"
  display_name = "Terraform plan (pull requests)"
  description  = "Solo lectura. GitHub Actions la usa para terraform plan en los pull requests."

  depends_on = [google_project_service.this]
}

resource "google_service_account" "apply" {
  project      = var.project_id
  account_id   = "bnt-common-tf-apply"
  display_name = "Terraform apply (rama ${var.apply_branch})"
  description  = "Aplica cambios. Solo la puede usar el pipeline desde la rama ${var.apply_branch}."

  depends_on = [google_project_service.this]
}

resource "google_project_iam_member" "plan" {
  for_each = toset(var.plan_sa_roles)

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.plan.email}"
}

resource "google_project_iam_member" "apply" {
  for_each = toset(var.apply_sa_roles)

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.apply.email}"
}

# Estado: apply lee y escribe (incluido el lock). Plan solo lee; el workflow
# de pull requests corre "terraform plan -lock=false" para no necesitar escribir.
resource "google_storage_bucket_iam_member" "apply_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.apply.email}"
}

resource "google_storage_bucket_iam_member" "plan_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.plan.email}"
}

# Ningún rol predefinido de solo lectura cubre Private Service Access sin dar
# además lectura de todo el proyecto (roles/viewer, que CIS pide no usar). Este
# rol propio da solo lo que el plan necesita para leer la conexión de PSA.
resource "google_project_iam_custom_role" "plan_extra_reader" {
  project     = var.project_id
  role_id     = "bntTerraformPlanReader"
  title       = "Terraform plan: lectura extra"
  description = "Permisos de solo lectura que los roles predefinidos de la cuenta de plan no cubren."
  permissions = [
    "servicenetworking.operations.get",
    "servicenetworking.operations.list",
    "servicenetworking.services.get",
    "servicenetworking.services.getConsumerConfig",
    "servicenetworking.services.getVpcServiceControls",
    "servicenetworking.services.listPeeredDnsDomains",
  ]
}

resource "google_project_iam_member" "plan_extra_reader" {
  project = var.project_id
  role    = google_project_iam_custom_role.plan_extra_reader.id
  member  = "serviceAccount:${google_service_account.plan.email}"
}
