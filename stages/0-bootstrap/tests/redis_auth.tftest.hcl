# Pruebas del permiso de la cuenta de plan para refrescar Memorystore con AUTH
# (ADR 0017). Proveedor simulado: no tocan GCP. Archivo aparte para no chocar
# con bootstrap.tftest.hcl.

mock_provider "google" {}

override_data {
  target = data.google_project.this
  values = { number = "123456789012" }
}

variables {
  project_id  = "bnt-sandbox-test"
  cost_center = "test"
}

run "plan_tiene_un_rol_propio_solo_con_get_auth_string" {
  command = plan

  assert {
    condition     = google_project_iam_custom_role.plan_redis_auth.role_id == "bntTerraformPlanRedisAuth"
    error_message = "La cuenta de plan debe tener un rol propio para Redis con AUTH."
  }

  # Exactamente ese permiso: nada que cambie la instancia ni otro recurso.
  assert {
    condition     = google_project_iam_custom_role.plan_redis_auth.permissions == toset(["redis.instances.getAuthString"])
    error_message = "El rol debe tener solo redis.instances.getAuthString."
  }
}

run "el_rol_es_de_la_cuenta_de_plan" {
  command = plan

  override_resource {
    target          = google_service_account.plan
    override_during = plan
    values = {
      email = "bnt-common-tf-plan@bnt-sandbox-test.iam.gserviceaccount.com"
      name  = "projects/bnt-sandbox-test/serviceAccounts/bnt-common-tf-plan@bnt-sandbox-test.iam.gserviceaccount.com"
    }
  }

  assert {
    condition     = google_project_iam_member.plan_redis_auth.member == "serviceAccount:bnt-common-tf-plan@bnt-sandbox-test.iam.gserviceaccount.com"
    error_message = "El permiso debe darse solo a la cuenta de plan."
  }
}

# La cuenta de apply ya lo tiene por roles/redis.admin: el rol nuevo no se le da.
run "la_cuenta_de_plan_sigue_sin_roles_de_redis_que_cambian" {
  command = plan

  assert {
    condition     = !contains(var.plan_sa_roles, "roles/redis.admin") && !contains(var.plan_sa_roles, "roles/redis.editor")
    error_message = "La cuenta de plan no debe poder cambiar instancias de Redis."
  }
}
