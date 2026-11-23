# Workload Identity Federation: GitHub Actions presenta un token OIDC firmado
# por GitHub y Google lo cambia por un token de corta duración de una cuenta
# de servicio. No existe ninguna llave que se pueda filtrar.

locals {
  github_issuer = "https://token.actions.githubusercontent.com"

  # Prefijo del claim sub con "immutable subject" (IDs numéricos).
  github_owner      = split("/", var.github_repository)[0]
  github_repo_name  = split("/", var.github_repository)[1]
  github_sub_prefix = "repo:${local.github_owner}@${var.github_repository_owner_id}/${local.github_repo_name}@${var.github_repository_id}"
  pool_path         = "projects/${data.google_project.this.number}/locations/global/workloadIdentityPools/${google_iam_workload_identity_pool.github.workload_identity_pool_id}"
}

resource "google_iam_workload_identity_pool" "github" {
  project                   = var.project_id
  workload_identity_pool_id = "bnt-github-pool"
  display_name              = "GitHub Actions"
  description               = "Identidades de los workflows de ${var.github_repository}"

  depends_on = [google_project_service.this]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  # Falso positivo: CKV_GCP_125 solo reconoce el sub "repo:dueño/repo:..." y no
  # el formato immutable subject de GitHub (repo:dueño@ID/repo@ID:...), que es
  # más seguro porque los IDs no cambian si se renombra el repo o el usuario.
  # La condición sí fija repositorio, dueño, rama y tipo de evento.
  #checkov:skip=CKV_GCP_125:Usa el sub immutable de GitHub (IDs numéricos), que checkov no reconoce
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

  # Primera barrera: solo se aceptan tokens de este repositorio (por su ID, que
  # no cambia aunque lo renombren) y solo de dos tipos de evento: un push a la
  # rama principal o un pull request. Cualquier otro token se rechaza aunque
  # esté bien firmado por GitHub.
  # OJO: si un workflow usa "environments" de GitHub, su sub cambia a
  # <prefijo>:environment:<nombre> y habría que agregarlo aquí.
  attribute_condition = "assertion.repository_id == '${var.github_repository_id}' && assertion.repository_owner_id == '${var.github_repository_owner_id}' && (assertion.sub == '${local.github_sub_prefix}:ref:refs/heads/${var.apply_branch}' || assertion.sub == '${local.github_sub_prefix}:pull_request')"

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

# La cuenta de build tiene la misma restricción que la de apply: solo desde la
# rama principal y solo si el workflow lo disparó alguien del equipo. Así nadie
# puede firmar una imagen desde un pull request.
resource "google_service_account_iam_member" "build_wif" {
  for_each = toset(var.apply_actors)

  service_account_id = google_service_account.build.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${local.pool_path}/attribute.actor_ref/${each.value}@refs/heads/${var.apply_branch}"
}

# La cuenta de despliegue, igual: solo desde la rama principal y solo si el
# workflow lo disparó alguien del equipo.
resource "google_service_account_iam_member" "deploy_wif" {
  for_each = toset(var.apply_actors)

  service_account_id = google_service_account.deploy.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${local.pool_path}/attribute.actor_ref/${each.value}@refs/heads/${var.apply_branch}"
}
