# Permisos del pipeline para el módulo backup-dr (Backup and DR para Cloud SQL).
# Van en un archivo propio para no tocar apply_sa_roles ni plan_sa_roles.
#
# ORDEN: 0-bootstrap se aplica en local y solo con el visto bueno del equipo.
# Hay que aplicarlo ANTES de fusionar lo que cablea backup-dr en 5-workloads;
# si no, el workflow Apply falla con permiso denegado al crear la bóveda.

# Apply: ningún rol predefinido cubre lo necesario sin dar mucho más.
# backupvaultAdmin no crea planes y backupUser no crea bóvedas ni planes; solo
# roles/backupdr.editor y roles/backupdr.admin cubren todo, pero además dan
# servidores de gestión, políticas de protección automática y prueba gratuita.
# Este rol propio deja solo lo que usan la bóveda, el plan y la asociación de
# Cloud SQL (permisos tomados de los roles predefinidos de la documentación
# oficial: https://cloud.google.com/iam/docs/roles-permissions/backupdr).
resource "google_project_iam_custom_role" "backup_dr_apply" {
  project     = var.project_id
  role_id     = "bntTerraformBackupDr"
  title       = "Terraform apply: Backup and DR para Cloud SQL"
  description = "Crea, cambia y borra bóvedas, planes y asociaciones de Backup and DR para instancias de Cloud SQL."
  permissions = [
    "backupdr.backupVaults.associate",
    "backupdr.backupVaults.create",
    "backupdr.backupVaults.delete",
    "backupdr.backupVaults.get",
    "backupdr.backupVaults.list",
    "backupdr.backupVaults.update",
    "backupdr.backupPlans.create",
    "backupdr.backupPlans.delete",
    "backupdr.backupPlans.get",
    "backupdr.backupPlans.list",
    "backupdr.backupPlans.update",
    "backupdr.backupPlans.useForCloudSqlInstance",
    "backupdr.backupPlanRevisions.get",
    "backupdr.backupPlanRevisions.list",
    "backupdr.backupPlanAssociations.createForCloudSqlInstance",
    "backupdr.backupPlanAssociations.deleteForCloudSqlInstance",
    "backupdr.backupPlanAssociations.fetchForCloudSqlInstance",
    "backupdr.backupPlanAssociations.getForCloudSqlInstance",
    "backupdr.backupPlanAssociations.list",
    "backupdr.backupPlanAssociations.updateForCloudSqlInstance",
    # Una bóveda no se borra mientras tenga fuentes de datos asociadas.
    "backupdr.bvdataSources.get",
    "backupdr.bvdataSources.list",
    "backupdr.locations.get",
    "backupdr.locations.list",
    "backupdr.operations.get",
    "backupdr.operations.list",
  ]
}

resource "google_project_iam_member" "backup_dr_apply" {
  project = var.project_id
  role    = google_project_iam_custom_role.backup_dr_apply.id
  member  = "serviceAccount:${google_service_account.apply.email}"
}

# Plan: el rol predefinido de lectura de Backup and DR (bóvedas, planes y
# asociaciones; no crea ni cambia nada).
resource "google_project_iam_member" "backup_dr_plan" {
  project = var.project_id
  role    = "roles/backupdr.viewer"
  member  = "serviceAccount:${google_service_account.plan.email}"
}
