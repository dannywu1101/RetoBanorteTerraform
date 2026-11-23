# Lo que necesitan las demás etapas y el workflow de GitHub Actions.

output "state_bucket" {
  description = "Bucket de estado: va en el backend gcs de cada etapa y en state_bucket de los spokes."
  value       = google_storage_bucket.state.name
}

output "state_kms_key" {
  description = "Llave KMS que cifra el estado."
  value       = google_kms_crypto_key.state.id
}

output "plan_service_account" {
  description = "Cuenta de solo lectura para terraform plan en pull requests."
  value       = google_service_account.plan.email
}

output "apply_service_account" {
  description = "Cuenta para terraform apply desde la rama principal."
  value       = google_service_account.apply.email
}

output "workload_identity_provider" {
  description = "Nombre completo del proveedor WIF; va en workload_identity_provider de google-github-actions/auth."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "apply_actors" {
  description = "Usuarios de GitHub que pueden disparar un apply."
  value       = var.apply_actors
}

output "github_repository" {
  description = "Repositorio autorizado a usar el pipeline."
  value       = var.github_repository
}

output "build_service_account" {
  description = "Cuenta del pipeline de build; va en la variable de GitHub GCP_BUILD_SA."
  value       = google_service_account.build.email
}

output "deploy_service_account" {
  description = "Cuenta del pipeline de despliegue; va en la variable de GitHub GCP_DEPLOY_SA."
  value       = google_service_account.deploy.email
}
