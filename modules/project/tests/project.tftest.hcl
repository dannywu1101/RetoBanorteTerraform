# Pruebas del módulo project. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  folder_key      = "dev"
  function        = "app"
  folder_id       = "folders/123456789012"
  billing_account = "ABCDEF-123456-ABCDEF"
  apis            = ["compute.googleapis.com", "container.googleapis.com"]
  labels = {
    env         = "dev"
    app         = "app"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "nombre_segun_convencion" {
  command = plan

  assert {
    condition     = google_project.this.project_id == "bnt-dev-app-01" && google_project.this.name == "bnt-dev-app-01"
    error_message = "El ID debe ser bnt-<carpeta>-<función>-<nn> con dos dígitos."
  }

  assert {
    condition     = length(google_compute_shared_vpc_service_project.this) == 0
    error_message = "Sin proyecto host no debe haber adjunto a Shared VPC."
  }
}

run "nombre_sin_numero" {
  command = plan

  variables {
    folder_key = "common"
    function   = "net-hub"
    sequence   = null
    labels = {
      env         = "common"
      app         = "network"
      owner       = "gcp-red-admins"
      cost_center = "test"
      managed_by  = "terraform"
    }
  }

  assert {
    condition     = google_project.this.project_id == "bnt-common-net-hub"
    error_message = "Con sequence = null el ID no lleva sufijo numérico."
  }
}

run "carpeta_y_facturacion" {
  command = plan

  assert {
    condition     = google_project.this.folder_id == "folders/123456789012" && google_project.this.billing_account == "ABCDEF-123456-ABCDEF"
    error_message = "El proyecto debe quedar en la carpeta y la cuenta de facturación pedidas."
  }
}

run "sin_red_default" {
  command = plan

  assert {
    condition     = google_project.this.auto_create_network == false
    error_message = "El proyecto no debe crear la red default."
  }
}

run "apis_pedidas" {
  command = plan

  assert {
    condition     = toset(keys(google_project_service.this)) == toset(["compute.googleapis.com", "container.googleapis.com"])
    error_message = "Debe habilitarse una API por cada entrada de apis."
  }

  assert {
    condition     = alltrue([for s in google_project_service.this : s.disable_on_destroy == false])
    error_message = "Las APIs no deben deshabilitarse al destruir."
  }
}

run "cuenta_por_defecto_deshabilitada" {
  command = plan

  assert {
    condition     = google_project_default_service_accounts.this.action == "DISABLE" && google_project_default_service_accounts.this.restore_policy == "REVERT"
    error_message = "La cuenta de servicio por defecto debe deshabilitarse con restore_policy REVERT."
  }
}

run "no_se_borra_por_defecto" {
  command = plan

  assert {
    condition     = google_project.this.deletion_policy == "PREVENT"
    error_message = "El proyecto debe estar protegido contra borrado por defecto."
  }
}

run "adjunto_a_shared_vpc" {
  command = plan

  variables {
    shared_vpc_host_project = "bnt-common-net-hub"
  }

  assert {
    condition     = length(google_compute_shared_vpc_service_project.this) == 1 && google_compute_shared_vpc_service_project.this[0].host_project == "bnt-common-net-hub"
    error_message = "Con proyecto host debe adjuntarse a la Shared VPC."
  }
}

run "etiquetas" {
  command = plan

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : contains(keys(google_project.this.labels), k)]) && google_project.this.labels["managed_by"] == "terraform"
    error_message = "El proyecto debe llevar las cinco etiquetas obligatorias."
  }
}

run "falla_con_carpeta_desconocida" {
  command = plan

  variables {
    folder_key = "staging"
  }

  expect_failures = [var.folder_key]
}

run "falla_con_funcion_invalida" {
  command = plan

  variables {
    function = "App_Web"
  }

  expect_failures = [var.function]
}

run "falla_con_secuencia_fuera_de_rango" {
  command = plan

  variables {
    sequence = 100
  }

  expect_failures = [var.sequence]
}

run "falla_con_carpeta_invalida" {
  command = plan

  variables {
    folder_id = "123456789012"
  }

  expect_failures = [var.folder_id]
}

run "falla_con_facturacion_invalida" {
  command = plan

  variables {
    billing_account = "abc-123"
  }

  expect_failures = [var.billing_account]
}

run "falla_con_etiqueta_env_distinta_de_la_carpeta" {
  command = plan

  variables {
    labels = {
      env         = "prod"
      app         = "app"
      owner       = "gcp-desarrolladores"
      cost_center = "test"
      managed_by  = "terraform"
    }
  }

  expect_failures = [var.labels]
}
