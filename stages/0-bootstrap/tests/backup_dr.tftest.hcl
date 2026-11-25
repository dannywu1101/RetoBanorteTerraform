# Pruebas de los permisos de Backup and DR en 0-bootstrap. Proveedor simulado:
# no tocan GCP. Archivo aparte para no chocar con bootstrap.tftest.hcl.

mock_provider "google" {}

override_data {
  target = data.google_project.this
  values = { number = "123456789012" }
}

variables {
  project_id  = "bnt-sandbox-test"
  cost_center = "test"
}

run "apply_tiene_un_rol_propio_de_backup_and_dr" {
  command = plan

  assert {
    condition     = google_project_iam_custom_role.backup_dr_apply.role_id == "bntTerraformBackupDr"
    error_message = "El rol propio de Backup and DR para apply debe llamarse bntTerraformBackupDr."
  }

  assert {
    condition     = alltrue([for p in ["backupdr.backupVaults.create", "backupdr.backupPlans.create", "backupdr.backupPlans.useForCloudSqlInstance", "backupdr.backupPlanAssociations.createForCloudSqlInstance", "backupdr.operations.get"] : contains(google_project_iam_custom_role.backup_dr_apply.permissions, p)])
    error_message = "El rol debe poder crear bóveda, plan y asociación de Cloud SQL y leer las operaciones."
  }
}

run "el_rol_de_apply_no_toca_otras_cargas_de_backup_and_dr" {
  command = plan

  assert {
    condition     = alltrue([for p in google_project_iam_custom_role.backup_dr_apply.permissions : startswith(p, "backupdr.") && !strcontains(p, "ForCompute") && !strcontains(p, "ForAlloydb") && !strcontains(p, "managementServers") && !strcontains(p, "autoProtection")])
    error_message = "El rol solo debe cubrir Cloud SQL: nada de Compute, AlloyDB, servidores de gestión ni protección automática."
  }

  assert {
    condition     = !contains(google_project_iam_custom_role.backup_dr_apply.permissions, "backupdr.bvbackups.delete")
    error_message = "El pipeline no debe poder borrar respaldos."
  }
}

run "apply_recibe_el_rol_propio_y_plan_solo_lectura" {
  command = plan

  assert {
    condition     = google_project_iam_member.backup_dr_plan.role == "roles/backupdr.viewer"
    error_message = "La cuenta de plan solo debe leer Backup and DR (roles/backupdr.viewer)."
  }

  assert {
    condition     = startswith(google_project_iam_member.backup_dr_apply.member, "serviceAccount:")
    error_message = "El rol de apply se da a la cuenta de servicio de apply."
  }
}
