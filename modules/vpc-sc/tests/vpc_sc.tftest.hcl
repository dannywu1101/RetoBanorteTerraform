# Pruebas del módulo vpc-sc. Proveedor simulado: no tocan GCP.
# Los valores son ficticios. Solo se afirma sobre lo que el módulo escribe;
# el nombre de la política creada es calculado y el simulado no lo conoce.
# Los nombres de servicios y RESTRICTED-SERVICES salen de memoria: sin
# confirmar contra GCP (el simulado no los valida).

mock_provider "google" {}

variables {
  organization_id = "000000000000"
  project_numbers = {
    prod_app = "111111111111"
  }
}

run "dry_run_por_defecto" {
  command = plan

  assert {
    condition     = google_access_context_manager_service_perimeter.this.use_explicit_dry_run_spec == true
    error_message = "Por defecto el perímetro debe estar en modo dry-run (use_explicit_dry_run_spec)."
  }

  assert {
    condition     = length(google_access_context_manager_service_perimeter.this.spec) == 1 && length(google_access_context_manager_service_perimeter.this.status) == 0
    error_message = "En dry-run la configuración va en spec y status debe quedar vacío."
  }

  assert {
    condition     = output.dry_run == true
    error_message = "La salida dry_run debe ser true por defecto."
  }
}

run "modo_forzado_usa_status" {
  command = plan

  variables {
    dry_run = false
  }

  assert {
    condition     = length(google_access_context_manager_service_perimeter.this.status) == 1 && length(google_access_context_manager_service_perimeter.this.spec) == 0
    error_message = "Con dry_run = false la configuración va en status y spec debe quedar vacío."
  }

  assert {
    condition     = google_access_context_manager_service_perimeter.this.use_explicit_dry_run_spec == false
    error_message = "Con dry_run = false no debe usarse la especificación de dry-run."
  }

  assert {
    condition     = contains(google_access_context_manager_service_perimeter.this.status[0].restricted_services, "storage.googleapis.com")
    error_message = "En modo forzado los servicios restringidos deben ir en status."
  }
}

run "servicios_de_datos_restringidos" {
  command = plan

  assert {
    condition = alltrue([
      for s in ["sqladmin", "storage", "redis", "file", "secretmanager"] :
      contains(google_access_context_manager_service_perimeter.this.spec[0].restricted_services, "${s}.googleapis.com")
    ])
    error_message = "Cloud SQL, Storage, Redis, Filestore y Secret Manager deben estar restringidos."
  }

  assert {
    condition     = google_access_context_manager_service_perimeter.this.spec[0].vpc_accessible_services[0].enable_restriction == true
    error_message = "Dentro del perímetro solo deben ser accesibles los servicios restringidos."
  }

  assert {
    condition     = contains(google_access_context_manager_service_perimeter.this.spec[0].vpc_accessible_services[0].allowed_services, "RESTRICTED-SERVICES")
    error_message = "allowed_services debe ser RESTRICTED-SERVICES."
  }
}

run "proyectos_de_prod_dentro" {
  command = plan

  assert {
    condition     = contains(google_access_context_manager_service_perimeter.this.spec[0].resources, "projects/111111111111")
    error_message = "El proyecto de prod debe quedar dentro del perímetro como projects/<número>."
  }
}

run "crea_la_politica_si_no_se_recibe" {
  command = plan

  assert {
    condition     = length(google_access_context_manager_access_policy.this) == 1
    error_message = "Sin access_policy_id el módulo debe crear la política de acceso."
  }

  assert {
    condition     = google_access_context_manager_access_policy.this[0].parent == "organizations/000000000000"
    error_message = "La política debe colgar de la organización."
  }
}

run "reusa_la_politica_existente" {
  command = plan

  variables {
    access_policy_id = "222222222222"
  }

  assert {
    condition     = length(google_access_context_manager_access_policy.this) == 0
    error_message = "Con access_policy_id el módulo no debe crear otra política."
  }

  assert {
    condition     = google_access_context_manager_service_perimeter.this.parent == "accessPolicies/222222222222"
    error_message = "El perímetro debe colgar de la política recibida."
  }

  assert {
    condition     = output.access_policy_id == "222222222222"
    error_message = "La salida access_policy_id debe ser la política recibida."
  }
}

run "el_pipeline_puede_entrar" {
  command = plan

  variables {
    ingress_identities = {
      pipeline = "serviceAccount:bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com"
    }
  }

  assert {
    condition     = length(google_access_context_manager_service_perimeter.this.spec[0].ingress_policies) == 1
    error_message = "Debe haber una regla de entrada por cada identidad."
  }

  assert {
    condition     = contains(google_access_context_manager_service_perimeter.this.spec[0].ingress_policies[0].ingress_from[0].identities, "serviceAccount:bnt-common-tf-apply@bnt-sandbox-test.iam.gserviceaccount.com")
    error_message = "La cuenta del pipeline debe poder entrar al perímetro."
  }
}

run "sin_entrada_por_defecto" {
  command = plan

  assert {
    condition     = length(google_access_context_manager_service_perimeter.this.spec[0].ingress_policies) == 0
    error_message = "Sin ingress_identities no debe haber reglas de entrada."
  }
}

run "falla_con_organizacion_no_numerica" {
  command = plan

  variables {
    organization_id = "banorte.com"
  }

  expect_failures = [var.organization_id]
}

run "falla_con_nombre_de_perimetro_con_guiones" {
  command = plan

  variables {
    perimeter_name = "bnt-prod-perimeter"
  }

  expect_failures = [var.perimeter_name]
}

run "falla_sin_proyectos" {
  command = plan

  variables {
    project_numbers = {}
  }

  expect_failures = [var.project_numbers]
}

run "falla_con_identidad_de_persona" {
  command = plan

  variables {
    ingress_identities = {
      persona = "user:alguien@example.com"
    }
  }

  expect_failures = [var.ingress_identities]
}
