# Cuatro identidades para el pipeline, sin llaves JSON (regla 2):
#   - plan:  solo lectura; la usan los pull requests
#   - apply: puede cambiar la infraestructura; solo desde la rama principal
#   - build: construye, sube y firma imágenes; solo desde la rama principal
#   - deploy: despliega las imágenes firmadas en GKE; solo desde la rama principal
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

resource "google_service_account" "build" {
  project      = var.project_id
  account_id   = "bnt-common-build"
  display_name = "Build de imágenes (rama ${var.apply_branch})"
  description  = "Construye, sube y firma imágenes. Solo la puede usar el pipeline desde la rama ${var.apply_branch}."

  depends_on = [google_project_service.this]
}

# Único permiso de proyecto de la cuenta de build: registrar la firma de una
# imagen (una "ocurrencia" de Container Analysis). Subir al repositorio y usar
# la llave de firma son permisos por recurso que da 2-security.
resource "google_project_iam_member" "build" {
  for_each = toset(["roles/containeranalysis.occurrences.editor"])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.build.email}"
}

resource "google_service_account" "deploy" {
  project      = var.project_id
  account_id   = "bnt-common-deploy"
  display_name = "Despliegue a GKE (rama ${var.apply_branch})"
  description  = "Despliega las imágenes firmadas en GKE. Solo la puede usar el pipeline desde la rama ${var.apply_branch}."

  depends_on = [google_project_service.this]
}

# container.developer deja crear y cambiar cargas dentro de los clústeres del
# proyecto, pero no crear ni modificar clústeres ni tocar IAM. Solo alcanza los
# clústeres cuyo endpoint DNS acepta tráfico externo (hoy, solo dev; ADR 0013).
# En landing zone cada entorno es un proyecto y este permiso se daría por
# entorno.
resource "google_project_iam_member" "deploy" {
  for_each = toset(["roles/container.developer"])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.deploy.email}"
}

resource "google_project_iam_member" "plan" {
  for_each = toset(var.plan_sa_roles)

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.plan.email}"
}

resource "google_project_iam_member" "apply" {
  # 5-workloads crea las cuentas de la app y de los nodos: sin
  # serviceAccountAdmin el pipeline no puede desplegar cómputo. Service Account
  # User NO va aquí (CIS 1.6 y 1.8): cada módulo que crea una cuenta que el
  # pipeline usa (gke, llm-server, cloud-run) se lo da solo sobre esa cuenta.
  # Riesgo aceptado (ADR 0006 y 0022): serviceAccountAdmin incluye
  # setIamPolicy sobre cualquier cuenta del proyecto, así que la cuenta de apply
  # podría darse Service Account User sobre otra; solo la usan los miembros del
  # equipo desde main y sus permisos de proyecto de IAM están limitados por
  # condición.
  #checkov:skip=CKV_GCP_49:serviceAccountAdmin para crear las cuentas de 5-workloads; Service Account User va por cuenta (CIS 1.6); riesgo en ADR 0006 y 0022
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
    # Buckets de datos de 5-workloads (sin leer los objetos).
    "storage.buckets.get",
    "storage.buckets.getIamPolicy",
  ]
}

resource "google_project_iam_member" "plan_extra_reader" {
  project = var.project_id
  role    = google_project_iam_custom_role.plan_extra_reader.id
  member  = "serviceAccount:${google_service_account.plan.email}"
}

# 5-workloads da roles de proyecto a la cuenta de los nodos y a la de la app.
# Para eso la cuenta de apply necesita projectIamAdmin, que sin límite le
# permitiría darse a sí misma owner. La condición de IAM limita los roles que
# puede otorgar o quitar a exactamente esta lista.
locals {
  apply_grantable_roles = [
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
    "roles/artifactregistry.reader",
    "roles/cloudsql.client",
    "roles/cloudsql.instanceUser",
  ]
}

resource "google_project_iam_member" "apply_limited_iam_admin" {
  project = var.project_id
  role    = "roles/resourcemanager.projectIamAdmin"
  member  = "serviceAccount:${google_service_account.apply.email}"

  condition {
    title       = "solo-roles-de-cargas"
    description = "Solo puede otorgar o quitar los roles que usa 5-workloads; nunca owner, editor ni roles de IAM."
    expression  = "api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly([${join(", ", [for r in local.apply_grantable_roles : "'${r}'"])}])"
  }
}
