# GitOps en prod (ADR 0014): el clúster jala sus manifiestos; nadie entra desde
# fuera para desplegar. El workflow Build publica el paquete y este archivo
# decide cuál corre prod.
#
# PROMOVER A PROD = cambiar el valor por defecto de gitops_package_digest
# (variables.tf) por pull request. El apply de prod pide 2 aprobaciones.

locals {
  gitops_repository = "bnt-common-config"
  gitops_package    = "${local.region}-docker.pkg.dev/${local.project_id}/${local.gitops_repository}/${local.env}"
}

module "config_sync" {
  source = "../../../../modules/config-sync"
  count  = var.gitops_package_digest == null ? 0 : 1

  project_id             = local.project_id
  env                    = local.env
  cluster_id             = module.gke.cluster_id
  workload_identity_pool = module.gke.workload_identity_pool
  package                = local.gitops_package
  package_digest         = var.gitops_package_digest
  repository_name        = local.gitops_repository
  labels                 = local.labels
}
