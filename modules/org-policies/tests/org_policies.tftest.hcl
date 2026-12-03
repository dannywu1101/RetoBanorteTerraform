# Pruebas del módulo org-policies. Proveedor simulado: no tocan GCP.
# Comprueban la forma del plan, no que los nombres de constraints existan.

mock_provider "google" {}

variables {
  parent = "organizations/123456789012"
}

run "cuatro_prohibiciones_por_defecto" {
  command = plan

  assert {
    condition = (
      length(google_org_policy_policy.boolean) == 2 &&
      length(google_org_policy_policy.deny_all) == 1 &&
      length(google_org_policy_policy.locations) == 1
    )
    error_message = "Por defecto deben crearse dos booleanas, una deny_all y una de ubicaciones."
  }

  assert {
    condition = toset(keys(output.policy_names)) == toset([
      "iam.disableServiceAccountKeyCreation",
      "compute.skipDefaultNetworkCreation",
      "compute.vmExternalIpAccess",
      "gcp.resourceLocations",
    ])
    error_message = "policy_names debe tener las cuatro prohibiciones por defecto."
  }
}

run "sin_ip_publica_niega_todo" {
  command = plan

  assert {
    condition     = google_org_policy_policy.deny_all["compute.vmExternalIpAccess"].spec[0].rules[0].deny_all == "TRUE"
    error_message = "compute.vmExternalIpAccess debe negar todo."
  }

  assert {
    condition     = google_org_policy_policy.deny_all["compute.vmExternalIpAccess"].name == "organizations/123456789012/policies/compute.vmExternalIpAccess"
    error_message = "El nombre de la política debe ser <parent>/policies/<constraint>."
  }
}

run "sin_llaves_y_sin_red_default_forzadas" {
  command = plan

  assert {
    condition = alltrue([
      for k in ["iam.disableServiceAccountKeyCreation", "compute.skipDefaultNetworkCreation"] :
      google_org_policy_policy.boolean[k].spec[0].rules[0].enforce == "TRUE"
    ])
    error_message = "Las dos restricciones booleanas deben forzarse (enforce = TRUE)."
  }
}

run "solo_las_dos_regiones" {
  command = plan

  assert {
    condition     = google_org_policy_policy.locations[0].name == "organizations/123456789012/policies/gcp.resourceLocations"
    error_message = "La política de ubicaciones debe ser gcp.resourceLocations."
  }

  assert {
    condition = (
      toset(google_org_policy_policy.locations[0].spec[0].rules[0].values[0].allowed_values) ==
      toset(["in:us-central1-locations", "in:us-east4-locations"])
    )
    error_message = "Solo deben permitirse us-central1 y us-east4."
  }
}

run "en_carpeta" {
  command = plan

  variables {
    parent = "folders/987654321"
  }

  assert {
    condition     = google_org_policy_policy.deny_all["compute.vmExternalIpAccess"].parent == "folders/987654321"
    error_message = "La política debe colgar de la carpeta recibida."
  }

  assert {
    condition     = google_org_policy_policy.deny_all["compute.vmExternalIpAccess"].name == "folders/987654321/policies/compute.vmExternalIpAccess"
    error_message = "El nombre debe usar la carpeta como padre."
  }
}

# GCP solo admite dry_run_spec con constraints administradas (y cuatro
# heredadas): la prueba usa constraints administradas y sin ubicaciones.
run "modo_auditoria" {
  command = plan

  variables {
    dry_run              = true
    boolean_constraints  = ["iam.managed.disableServiceAccountKeyCreation"]
    deny_all_constraints = []
    allowed_locations    = []
  }

  assert {
    condition = alltrue(concat(
      [for p in google_org_policy_policy.boolean : length(p.spec) == 0 && length(p.dry_run_spec) == 1],
      [for p in google_org_policy_policy.deny_all : length(p.spec) == 0 && length(p.dry_run_spec) == 1],
      [for p in google_org_policy_policy.locations : length(p.spec) == 0 && length(p.dry_run_spec) == 1],
    ))
    error_message = "Con dry_run = true todas las políticas deben usar dry_run_spec y ninguna spec."
  }
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    allowed_locations = ["us-central1", "europe-west1"]
  }

  expect_failures = [var.allowed_locations]
}

run "falla_con_parent_invalido" {
  command = plan

  variables {
    parent = "billingAccounts/123"
  }

  expect_failures = [var.parent]
}

run "falla_con_constraint_mal_escrito" {
  command = plan

  variables {
    boolean_constraints = ["constraints/iam.disableServiceAccountKeyCreation"]
  }

  expect_failures = [var.boolean_constraints]
}

# Con las constraints heredadas por defecto, dry_run_spec lo rechaza la API.
run "falla_modo_auditoria_con_constraints_heredadas" {
  command = plan

  variables {
    dry_run = true
  }

  expect_failures = [var.dry_run]
}

# gcp.resourceLocations tampoco admite modo de prueba.
run "falla_modo_auditoria_con_ubicaciones" {
  command = plan

  variables {
    dry_run              = true
    boolean_constraints  = ["iam.managed.disableServiceAccountKeyCreation"]
    deny_all_constraints = []
  }

  expect_failures = [var.dry_run]
}
