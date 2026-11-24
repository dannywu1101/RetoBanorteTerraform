# Pruebas de 4-projects. Proveedor simulado: no tocan GCP ni piden credenciales.
# Los estados de 1-org, 0-bootstrap y 3-networks se simulan con override_data.
# Todos los valores son ficticios. Las pruebas comprueban la forma del plan,
# no que GCP lo acepte (nombres de APIs y de servicios sin confirmar).

mock_provider "google" {}

override_data {
  target = data.terraform_remote_state.org
  values = {
    outputs = {
      org_id = "123456789012"
      folder_ids = {
        bootstrap = "folders/999999999991"
        common    = "folders/999999999992"
        dev       = "folders/111111111111"
        qa        = "folders/222222222222"
        prod      = "folders/333333333333"
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.bootstrap
  values = {
    outputs = {
      plan_service_account  = "bnt-common-tf-plan@bnt-seed-test.iam.gserviceaccount.com"
      apply_service_account = "bnt-common-tf-apply@bnt-seed-test.iam.gserviceaccount.com"
    }
  }
}

override_data {
  target = data.terraform_remote_state.network["dev"]
  values = { outputs = { project_id = "bnt-dev-net-host-test" } }
}

override_data {
  target = data.terraform_remote_state.network["qa"]
  values = { outputs = { project_id = "bnt-qa-net-host-test" } }
}

override_data {
  target = data.terraform_remote_state.network["prod"]
  values = { outputs = { project_id = "bnt-prod-net-host-test" } }
}

# El número de proyecto lo calcula GCP; se fija uno distinto por proyecto para
# poder comprobar cuál entra al perímetro.
override_resource {
  target          = module.projects["dev"].google_project.this
  override_during = plan
  values          = { number = "100000000001" }
}

override_resource {
  target          = module.projects["qa"].google_project.this
  override_during = plan
  values          = { number = "200000000002" }
}

override_resource {
  target          = module.projects["prod"].google_project.this
  override_during = plan
  values          = { number = "300000000003" }
}

variables {
  state_bucket    = "bnt-common-tfstate-test"
  billing_account = "ABCDEF-123456-ABCDEF"
  cost_center     = "test"
}

run "un_proyecto_por_entorno" {
  command = plan

  assert {
    condition     = length(module.projects) == 3
    error_message = "Debe haber exactamente tres proyectos: dev, qa y prod."
  }

  assert {
    condition = output.project_ids == {
      dev  = "bnt-dev-app-01"
      qa   = "bnt-qa-app-01"
      prod = "bnt-prod-app-01"
    }
    error_message = "Los proyectos deben llamarse bnt-<entorno>-app-01."
  }
}

run "cada_proyecto_en_su_carpeta" {
  command = plan

  assert {
    condition     = local.project_settings["dev"].folder_id == "folders/111111111111"
    error_message = "El proyecto de dev debe ir en la carpeta dev de 1-org."
  }

  assert {
    condition     = local.project_settings["qa"].folder_id == "folders/222222222222"
    error_message = "El proyecto de qa debe ir en la carpeta qa de 1-org."
  }

  assert {
    condition     = local.project_settings["prod"].folder_id == "folders/333333333333"
    error_message = "El proyecto de prod debe ir en la carpeta prod de 1-org."
  }
}

run "apis_habilitadas_en_cada_proyecto" {
  command = plan

  # La unión de stages/0-bootstrap/apis.tf (11) y stages/2-security/apis.tf (10).
  assert {
    condition     = length(var.apis) == 21
    error_message = "La lista por defecto debe ser la unión de las APIs de 0-bootstrap y 2-security (21)."
  }

  assert {
    condition     = alltrue([for k in ["dev", "qa", "prod"] : toset(module.projects[k].enabled_apis) == var.apis])
    error_message = "Cada proyecto debe habilitar todas las APIs de var.apis."
  }

  assert {
    condition = alltrue([for a in [
      "compute.googleapis.com", "container.googleapis.com", "sqladmin.googleapis.com",
      "servicenetworking.googleapis.com", "cloudkms.googleapis.com", "secretmanager.googleapis.com",
      "binaryauthorization.googleapis.com", "artifactregistry.googleapis.com",
    ] : contains(module.projects["prod"].enabled_apis, a)])
    error_message = "Faltan APIs que la plataforma necesita en prod."
  }
}

run "etiquetas_de_banorte" {
  command = plan

  assert {
    condition = alltrue([for k in ["dev", "qa", "prod"] :
      sort(keys(local.project_settings[k].labels)) == tolist(["app", "cost_center", "env", "managed_by", "owner"])
    ])
    error_message = "Cada proyecto debe llevar las cinco etiquetas de Banorte."
  }

  assert {
    condition     = alltrue([for k in ["dev", "qa", "prod"] : local.project_settings[k].labels.env == k])
    error_message = "La etiqueta env debe ser el entorno del proyecto."
  }

  assert {
    condition     = local.project_settings["prod"].labels.cost_center == "test" && local.project_settings["prod"].labels.managed_by == "terraform"
    error_message = "cost_center sale de la variable y managed_by es terraform."
  }
}

run "adjunto_al_host_de_shared_vpc" {
  command = plan

  assert {
    condition = { for k, p in local.project_settings : k => p.shared_vpc_host_project } == {
      dev  = "bnt-dev-net-host-test"
      qa   = "bnt-qa-net-host-test"
      prod = "bnt-prod-net-host-test"
    }
    error_message = "Cada proyecto se adjunta al proyecto host de 3-networks de su entorno."
  }
}

run "shared_vpc_se_puede_apagar" {
  command = plan

  variables {
    projects = {
      dev  = { folder_key = "dev", attach_shared_vpc = false }
      qa   = { folder_key = "qa" }
      prod = { folder_key = "prod" }
    }
  }

  assert {
    condition     = local.project_settings["dev"].shared_vpc_host_project == null
    error_message = "Con el interruptor apagado el proyecto no se adjunta a ninguna Shared VPC."
  }

  assert {
    condition     = !contains(keys(data.terraform_remote_state.network), "dev")
    error_message = "Con el interruptor apagado no se lee el estado de 3-networks de ese entorno."
  }

  assert {
    condition     = local.project_settings["prod"].shared_vpc_host_project == "bnt-prod-net-host-test"
    error_message = "Apagar un proyecto no cambia el adjunto de los demás."
  }
}

run "solo_prod_en_el_perimetro" {
  command = plan

  assert {
    condition     = local.perimeter_project_numbers == { prod = "300000000003" }
    error_message = "El perímetro solo debe llevar el número del proyecto de prod."
  }

  assert {
    condition     = output.project_numbers["dev"] == "100000000001" && output.project_numbers["qa"] == "200000000002"
    error_message = "dev y qa existen como proyectos pero quedan fuera del perímetro."
  }

  assert {
    condition     = output.perimeter_name == "bnt_prod_perimeter"
    error_message = "El perímetro debe llamarse bnt_prod_perimeter."
  }

  assert {
    condition = local.perimeter_ingress_identities == {
      tf_plan  = "serviceAccount:bnt-common-tf-plan@bnt-seed-test.iam.gserviceaccount.com"
      tf_apply = "serviceAccount:bnt-common-tf-apply@bnt-seed-test.iam.gserviceaccount.com"
    }
    error_message = "Solo las cuentas del pipeline (0-bootstrap) pueden entrar al perímetro."
  }
}

run "perimetro_en_dry_run_por_defecto" {
  command = plan

  assert {
    condition     = length(module.vpc_sc) == 1 && module.vpc_sc[0].dry_run == true
    error_message = "Por defecto el perímetro existe y solo audita (dry-run)."
  }

  assert {
    condition     = output.vpc_sc_dry_run == true
    error_message = "La salida vpc_sc_dry_run debe ser true por defecto."
  }
}

run "sin_perimetro_si_se_apaga" {
  command = plan

  variables {
    vpc_sc_enabled = false
  }

  assert {
    condition     = length(module.vpc_sc) == 0
    error_message = "Con vpc_sc_enabled = false no debe crearse el perímetro."
  }

  assert {
    condition     = output.perimeter_name == null && output.vpc_sc_dry_run == null
    error_message = "Sin perímetro, sus salidas quedan en null."
  }

  assert {
    condition     = length(module.projects) == 3
    error_message = "Apagar el perímetro no quita proyectos."
  }
}

run "falla_con_facturacion_invalida" {
  command = plan

  variables {
    billing_account = "cuenta-invalida"
  }

  expect_failures = [var.billing_account]
}
