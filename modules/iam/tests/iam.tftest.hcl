# Pruebas del módulo iam. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  scope     = "folder"
  target_id = "folders/123456789012"
  bindings = {
    devs = {
      member = "group:gcp-desarrolladores@example.com"
      roles  = ["roles/container.developer", "roles/logging.viewer"]
    }
    deploy = {
      member = "serviceAccount:bnt-common-deploy@example.iam.gserviceaccount.com"
      roles  = ["roles/container.developer"]
    }
  }
}

run "un_permiso_por_par_alias_rol" {
  command = plan

  assert {
    condition     = length(google_folder_iam_member.this) == 3
    error_message = "Debe haber un permiso por cada par alias/rol (3)."
  }

  assert {
    condition = alltrue([
      contains(keys(google_folder_iam_member.this), "devs/roles/container.developer"),
      contains(keys(google_folder_iam_member.this), "devs/roles/logging.viewer"),
      contains(keys(google_folder_iam_member.this), "deploy/roles/container.developer"),
    ])
    error_message = "Las claves deben tener la forma <alias>/<rol>."
  }

  assert {
    condition     = google_folder_iam_member.this["devs/roles/logging.viewer"].member == "group:gcp-desarrolladores@example.com"
    error_message = "El miembro debe ser el del alias."
  }
}

run "alcance_carpeta" {
  command = plan

  assert {
    condition     = length(google_folder_iam_member.this) == 3 && length(google_organization_iam_member.this) == 0 && length(google_project_iam_member.this) == 0
    error_message = "Con scope folder solo se crean permisos de carpeta."
  }

  assert {
    condition     = google_folder_iam_member.this["devs/roles/logging.viewer"].folder == "folders/123456789012"
    error_message = "La carpeta debe ser la pedida."
  }
}

run "alcance_organizacion" {
  command = plan

  variables {
    scope     = "organization"
    target_id = "organizations/123456789012"
  }

  assert {
    condition     = length(google_organization_iam_member.this) == 3 && length(google_folder_iam_member.this) == 0 && length(google_project_iam_member.this) == 0
    error_message = "Con scope organization solo se crean permisos de organización."
  }

  assert {
    condition     = google_organization_iam_member.this["devs/roles/logging.viewer"].org_id == "123456789012"
    error_message = "org_id debe ser el número sin prefijo."
  }
}

run "alcance_proyecto" {
  command = plan

  variables {
    scope     = "project"
    target_id = "bnt-sandbox-test"
  }

  assert {
    condition     = length(google_project_iam_member.this) == 3 && length(google_folder_iam_member.this) == 0 && length(google_organization_iam_member.this) == 0
    error_message = "Con scope project solo se crean permisos de proyecto."
  }

  assert {
    condition     = google_project_iam_member.this["devs/roles/logging.viewer"].project == "bnt-sandbox-test"
    error_message = "El proyecto debe ser el pedido."
  }
}

run "falla_permiso_a_persona" {
  command = plan

  variables {
    bindings = {
      persona = {
        member = "user:alguien@example.com"
        roles  = ["roles/logging.viewer"]
      }
    }
  }

  expect_failures = [var.bindings]
}

run "falla_rol_basico" {
  command = plan

  variables {
    bindings = {
      devs = {
        member = "group:gcp-desarrolladores@example.com"
        roles  = ["roles/editor"]
      }
    }
  }

  expect_failures = [var.bindings]
}

run "falla_alcance_desconocido" {
  command = plan

  variables {
    scope = "billing"
  }

  expect_failures = [var.scope]
}

run "falla_destino_que_no_corresponde" {
  command = plan

  variables {
    scope     = "organization"
    target_id = "folders/123456789012"
  }

  expect_failures = [var.target_id]
}

run "falla_rol_repetido" {
  command = plan

  variables {
    bindings = {
      devs = {
        member = "group:gcp-desarrolladores@example.com"
        roles  = ["roles/logging.viewer", "roles/logging.viewer"]
      }
    }
  }

  expect_failures = [var.bindings]
}
