# Workload Identity Federation: GitHub Actions presenta un token OIDC firmado
# por GitHub y Google lo cambia por un token de corta duración de una cuenta
# de servicio. No existe ninguna llave que se pueda filtrar.

locals {
  github_issuer = "https://token.actions.githubusercontent.com"
  pool_path     = "projects/${data.google_project.this.number}/locations/global/workloadIdentityPools/${google_iam_workload_identity_pool.github.workload_identity_pool_id}"
}

resource "google_iam_workload_identity_pool" "github" {
  project                   = var.project_id
  workload_identity_pool_id = "bnt-github-pool"
  display_name              = "GitHub Actions"
  description               = "Identidades de los workflows de ${var.github_repository}"

  depends_on = [google_project_service.this]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "bnt-github-oidc"
  display_name                       = "GitHub OIDC"

  # Qué datos del token de GitHub se copian a la identidad de Google.
  # repository_ref une repositorio y rama para poder dar permisos por rama.
  attribute_mapping = {
    "google.subject"           = "assertion.sub"
    "attribute.repository"     = "assertion.repository"
    "attribute.ref"            = "assertion.ref"
    "attribute.repository_ref" = "assertion.repository + '@' + assertion.ref"
    "attribute.actor_ref"      = "assertion.actor + '@' + assertion.ref"
  }

  # Primera barrera: solo se aceptan tokens de este repositorio y solo de dos
  # tipos de evento: un push a la rama principal o un pull request. Cualquier
  # otro token se rechaza aunque esté bien firmado por GitHub.
  # OJO: si un workflow usa "environments" de GitHub, su sub cambia a
  # repo:<repo>:environment:<nombre> y habría que agregarlo aquí.
  attribute_condition = "assertion.repository == '${var.github_repository}' && (assertion.sub == 'repo:${var.github_repository}:ref:refs/heads/${var.apply_branch}' || assertion.sub == 'repo:${var.github_repository}:pull_request')"

  oidc {
    issuer_uri = local.github_issuer
  }
}

# Cualquier workflow del repositorio (incluidos los pull requests) puede usar
# la cuenta de plan, que solo lee.
resource "google_service_account_iam_member" "plan_wif" {
  service_account_id = google_service_account.plan.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${local.pool_path}/attribute.repository/${var.github_repository}"
}

# Solo los workflows que corren en la rama principal Y que dispararon personas
# del equipo pueden usar la cuenta de apply. Un pull request desde otra rama no
# obtiene permisos de escritura, y un push hecho por alguien fuera de la lista
# (por ejemplo, un colaborador nuevo o un bot) tampoco. Es una defensa extra
# porque el plan gratuito de GitHub no permite proteger la rama main (ADR 0007).
# El atributo actor_ref no incluye el repositorio, pero la condición del
# proveedor ya rechaza tokens de cualquier otro repositorio.
resource "google_service_account_iam_member" "apply_wif" {
  for_each = toset(var.apply_actors)

  service_account_id = google_service_account.apply.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${local.pool_path}/attribute.actor_ref/${each.value}@refs/heads/${var.apply_branch}"
}
