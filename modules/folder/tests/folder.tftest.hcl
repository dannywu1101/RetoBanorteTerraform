# Pruebas del módulo folder. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

variables {
  parent = "organizations/123456789012"
  folders = {
    bootstrap = "bootstrap"
    common    = "common"
    dev       = "dev"
    qa        = "qa-env"
    prod      = "prod"
  }
}

run "una_carpeta_por_entrada" {
  command = plan

  assert {
    condition     = toset(keys(google_folder.this)) == toset(["bootstrap", "common", "dev", "qa", "prod"])
    error_message = "Debe crearse una carpeta por cada entrada de folders."
  }

  assert {
    condition     = alltrue([for k, f in google_folder.this : f.parent == "organizations/123456789012" && f.display_name == var.folders[k]])
    error_message = "Cada carpeta debe usar su nombre visible y colgar del padre indicado."
  }
}

run "protegidas_contra_borrado" {
  command = plan

  assert {
    condition     = alltrue([for f in google_folder.this : f.deletion_protection])
    error_message = "Las carpetas deben estar protegidas contra borrado por defecto."
  }
}

run "quitar_una_no_toca_las_demas" {
  command = plan

  variables {
    folders = {
      bootstrap = "bootstrap"
      common    = "common"
      dev       = "dev"
      prod      = "prod"
    }
  }

  assert {
    condition     = toset(keys(google_folder.this)) == toset(["bootstrap", "common", "dev", "prod"])
    error_message = "Quitar qa debe dejar solo las otras cuatro, direccionadas por clave."
  }

  assert {
    condition     = google_folder.this["prod"].display_name == "prod" && google_folder.this["dev"].display_name == "dev"
    error_message = "Las carpetas restantes no deben cambiar."
  }
}

run "falla_con_parent_invalido" {
  command = plan

  variables {
    parent = "banorte.com"
  }

  expect_failures = [var.parent]
}

run "falla_sin_carpetas" {
  command = plan

  variables {
    folders = {}
  }

  expect_failures = [var.folders]
}

run "falla_con_nombre_invalido" {
  command = plan

  variables {
    folders = { dev = "Dev Entorno" }
  }

  expect_failures = [var.folders]
}
