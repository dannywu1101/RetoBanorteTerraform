# Permiso de la cuenta de plan para refrescar Memorystore con AUTH (ADR 0017).
# Va en un archivo propio para no tocar plan_sa_roles.
#
# Con una instancia de Redis encendida, el proveedor pide la contraseña al
# refrescar y el plan del CI y el drift fallaban con
# "Error 403: Permission 'redis.instances.getAuthString' denied".
# roles/redis.viewer no incluye ese permiso y no hay rol predefinido de solo
# lectura que lo traiga sin dar más; este rol propio da solo ese.
#
# No cambia quién puede leer la contraseña: la cuenta de plan ya la lee del
# estado (roles/storage.objectViewer sobre el bucket; deuda del ADR 0017).
#
# Admitido en roles propios ("SUPPORTED"):
# https://docs.cloud.google.com/iam/docs/custom-roles-permissions-support
#
# ORDEN: 0-bootstrap se aplica en local y solo con el visto bueno del equipo.
# Hay que aplicarlo ANTES de encender Redis (redis_enabled = true en
# 5-workloads/envs/dev); si no, el plan del CI de ese PR falla.

resource "google_project_iam_custom_role" "plan_redis_auth" {
  project     = var.project_id
  role_id     = "bntTerraformPlanRedisAuth"
  title       = "Terraform plan: contraseña de Redis"
  description = "Lee la contraseña de AUTH de Memorystore al refrescar el estado (terraform plan)."
  permissions = ["redis.instances.getAuthString"]
}

resource "google_project_iam_member" "plan_redis_auth" {
  project = var.project_id
  role    = google_project_iam_custom_role.plan_redis_auth.id
  member  = "serviceAccount:${google_service_account.plan.email}"
}
