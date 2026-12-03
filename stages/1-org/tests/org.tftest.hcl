# Pruebas de 1-org. Proveedor simulado: no tocan GCP ni necesitan organización.
# Todos los valores son ficticios (organización 123456789012, dominio example.com).
#
# OJO: comprueban la FORMA del plan. Que los nombres de constraints y de roles
# existan en GCP solo se sabrá en un apply real (ver README, "Sin confirmar").

mock_provider "google" {}

# ID de cliente de Cloud Identity de la organización (padre de los grupos).
override_data {
  target = data.google_organization.this
  values = { directory_customer_id = "C0123abcd" }
}

# Cuenta de apply del pipeline (salida de 0-bootstrap). Solo se lee si se
# piden roles de organización para el pipeline.
override_data {
  target = data.terraform_remote_state.bootstrap
  values = { outputs = { apply_service_account = "bnt-common-tf-apply@bnt-bootstrap-seed-01.iam.gserviceaccount.com" } }
}

# El número del proyecto y el ID de la llave son calculados: no se conocen al
# planear. Se fijan aquí para poder comprobar el nombre del bucket y su llave.
override_resource {
  target          = module.logs_project.google_project.this
  override_during = plan
  values          = { number = "123456789012" }
}

override_resource {
  target          = module.logs_kms.google_kms_crypto_key.this
  override_during = plan
  values          = { id = "projects/bnt-common-logs-01/locations/us-central1/keyRings/bnt-common-logs-usc1-kr/cryptoKeys/logs" }
}

variables {
  org_id          = "123456789012"
  billing_account = "ABCDEF-123456-ABCDEF"
  groups_domain   = "example.com"
  cost_center     = "test"
  state_bucket    = "bnt-common-tfstate-test"

  group_members = {
    gcp-org-admins       = ["persona1@example.com"]
    gcp-red-admins       = ["persona2@example.com"]
    gcp-seguridad-admins = ["persona3@example.com"]
    gcp-desarrolladores  = ["persona4@example.com", "persona5@example.com"]
  }
}

run "cinco_carpetas" {
  command = plan

  assert {
    condition     = toset(keys(module.folders.folder_ids)) == toset(["bootstrap", "common", "dev", "qa", "prod"])
    error_message = "Deben existir las cinco carpetas del diseño."
  }

  assert {
    condition = local.folders == {
      bootstrap = "bnt-bootstrap"
      common    = "bnt-common"
      dev       = "bnt-dev"
      qa        = "bnt-qa"
      prod      = "bnt-prod"
    }
    error_message = "El nombre visible de cada carpeta debe ser bnt-<clave>."
  }
}

# Las 4 del diseño más las 3 de la decisión 5: 7 políticas en total.
run "politicas_en_la_raiz" {
  command = plan

  assert {
    condition = toset(keys(module.org_policies.policy_names)) == toset([
      "compute.vmExternalIpAccess",
      "iam.disableServiceAccountKeyCreation",
      "gcp.resourceLocations",
      "compute.skipDefaultNetworkCreation",
      "sql.restrictPublicIp",
      "storage.publicAccessPrevention",
      "iam.disableServiceAccountKeyUpload",
    ])
    error_message = "Deben existir las 4 políticas del diseño y las 3 de la decisión 5 (7 en total)."
  }

  assert {
    condition     = alltrue([for n in values(module.org_policies.policy_names) : startswith(n, "organizations/123456789012/policies/")])
    error_message = "Las políticas deben aplicarse en la raíz de la organización."
  }
}

run "desarrolladores_editan_dev_y_leen_qa_prod" {
  command = plan

  assert {
    condition = toset([for b in values(module.iam_folders["dev"].bindings) : b.role if b.member == "group:gcp-desarrolladores@example.com"]) == toset([
      "roles/container.developer",
      "roles/run.developer",
      "roles/cloudsql.client",
      "roles/storage.objectUser",
      "roles/logging.viewer",
      "roles/monitoring.viewer",
    ])
    error_message = "Los desarrolladores deben tener en dev los roles de edición del diseño."
  }

  assert {
    condition = alltrue([
      for f in ["qa", "prod"] :
      toset([for b in values(module.iam_folders[f].bindings) : b.role if b.member == "group:gcp-desarrolladores@example.com"]) == toset([
        "roles/browser",
        "roles/container.viewer",
        "roles/compute.viewer",
        "roles/cloudsql.viewer",
        "roles/logging.viewer",
        "roles/monitoring.viewer",
      ])
    ])
    error_message = "Los desarrolladores solo deben leer en qa y prod."
  }

  assert {
    condition = alltrue([
      for f in ["bootstrap", "common"] :
      length([for b in values(module.iam_folders[f].bindings) : b if b.member == "group:gcp-desarrolladores@example.com"]) == 0
    ])
    error_message = "Los desarrolladores no deben tener permisos en bootstrap ni en common."
  }
}

run "red_administra_solo_common" {
  command = plan

  assert {
    condition = toset([for b in values(module.iam_folders["common"].bindings) : b.role if b.member == "group:gcp-red-admins@example.com"]) == toset([
      "roles/compute.networkAdmin",
      "roles/compute.securityAdmin",
      "roles/dns.admin",
    ])
    error_message = "El grupo de red debe administrar la red en common."
  }

  assert {
    condition = alltrue([
      for f in ["dev", "qa", "prod"] :
      [for b in values(module.iam_folders[f].bindings) : b.role if b.member == "group:gcp-red-admins@example.com"] == ["roles/compute.networkViewer"]
    ])
    error_message = "El grupo de red solo debe ver la red en dev, qa y prod."
  }

  assert {
    condition     = length([for b in values(module.iam_folders["bootstrap"].bindings) : b if b.member == "group:gcp-red-admins@example.com"]) == 0
    error_message = "El grupo de red no debe tener permisos en bootstrap."
  }
}

run "seguridad_en_todas" {
  command = plan

  assert {
    condition = alltrue([
      for f in ["bootstrap", "common", "dev", "qa", "prod"] :
      toset([for b in values(module.iam_folders[f].bindings) : b.role if b.member == "group:gcp-seguridad-admins@example.com"]) == toset([
        "roles/cloudkms.admin",
        "roles/secretmanager.admin",
        "roles/iam.securityReviewer",
        "roles/logging.privateLogViewer",
      ])
    ])
    error_message = "El grupo de seguridad debe tener sus cuatro roles en las cinco carpetas."
  }
}

run "org_admins_solo_en_bootstrap" {
  command = plan

  assert {
    condition = toset([for b in values(module.iam_folders["bootstrap"].bindings) : b.role if b.member == "group:gcp-org-admins@example.com"]) == toset([
      "roles/resourcemanager.folderAdmin",
      "roles/resourcemanager.projectCreator",
    ])
    error_message = "gcp-org-admins debe poder crear carpetas y proyectos en bootstrap."
  }

  assert {
    condition = alltrue([
      for f in ["common", "dev", "qa", "prod"] :
      length([for b in values(module.iam_folders[f].bindings) : b if b.member == "group:gcp-org-admins@example.com"]) == 0
    ])
    error_message = "gcp-org-admins no debe tener permisos en las demás carpetas."
  }
}

run "ningun_permiso_a_personas" {
  command = plan

  variables {
    pipeline_org_roles = ["roles/resourcemanager.projectCreator"]
  }

  assert {
    condition = alltrue(flatten([
      for f in keys(module.iam_folders) : [for b in values(module.iam_folders[f].bindings) : startswith(b.member, "group:")]
    ]))
    error_message = "En las carpetas los permisos solo se dan a grupos."
  }

  assert {
    condition     = alltrue([for b in values(module.iam_org.bindings) : startswith(b.member, "group:") || startswith(b.member, "serviceAccount:")])
    error_message = "En la organización los permisos solo se dan a grupos o a la cuenta del pipeline."
  }

  assert {
    condition     = module.iam_org.bindings["pipeline/roles/resourcemanager.projectCreator"].member == "serviceAccount:bnt-common-tf-apply@bnt-bootstrap-seed-01.iam.gserviceaccount.com"
    error_message = "Los roles de pipeline_org_roles deben ir a la cuenta de apply de 0-bootstrap."
  }
}

run "grupos_con_el_dominio_dado" {
  command = plan

  assert {
    condition = output.group_emails == {
      gcp-org-admins       = "gcp-org-admins@example.com"
      gcp-red-admins       = "gcp-red-admins@example.com"
      gcp-seguridad-admins = "gcp-seguridad-admins@example.com"
      gcp-desarrolladores  = "gcp-desarrolladores@example.com"
    }
    error_message = "Los correos de los grupos deben usar el dominio de groups_domain."
  }

  assert {
    condition     = length(google_cloud_identity_group.this) == 4 && alltrue([for k, g in google_cloud_identity_group.this : g.group_key[0].id == "${k}@example.com"])
    error_message = "Deben crearse los cuatro grupos con su correo."
  }

  assert {
    condition     = alltrue([for g in google_cloud_identity_group.this : g.parent == "customers/C0123abcd"])
    error_message = "Los grupos deben colgar del cliente de Cloud Identity de la organización."
  }

  assert {
    condition     = length(google_cloud_identity_group_membership.this) == 5 && google_cloud_identity_group_membership.this["gcp-desarrolladores/persona5@example.com"].preferred_member_key[0].id == "persona5@example.com"
    error_message = "Debe crearse una membresía por cada integrante de group_members."
  }
}

run "sin_grupos_si_los_administra_banorte" {
  command = plan

  variables {
    manage_groups = false
  }

  assert {
    condition     = length(google_cloud_identity_group.this) == 0 && length(google_cloud_identity_group_membership.this) == 0
    error_message = "Con manage_groups = false no deben crearse grupos ni membresías."
  }

  assert {
    condition     = length(output.group_emails) == 4 && length(module.iam_folders["dev"].bindings) > 0
    error_message = "Los permisos deben seguir apuntando a los grupos aunque los administre Banorte."
  }
}

run "sink_de_toda_la_organizacion" {
  command = plan

  assert {
    condition     = google_logging_organization_sink.central.org_id == "123456789012" && google_logging_organization_sink.central.include_children
    error_message = "El sink debe ser de la organización e incluir carpetas y proyectos hijos."
  }

  assert {
    condition     = google_logging_organization_sink.central.destination == "storage.googleapis.com/bnt-common-logs-123456789012"
    error_message = "El sink debe escribir en el bucket central de logs."
  }

  assert {
    condition     = google_storage_bucket_iam_member.sink_writer.role == "roles/storage.objectCreator" && google_storage_bucket_iam_member.sink_writer.bucket == "bnt-common-logs-123456789012"
    error_message = "La identidad del sink solo debe poder crear objetos en el bucket de logs."
  }
}

run "bucket_con_llave_propia" {
  command = plan

  assert {
    condition     = module.logs_project.project_id == "bnt-common-logs-01"
    error_message = "El proyecto de logs debe llamarse bnt-common-logs-01."
  }

  assert {
    condition     = module.logs_bucket.name == "bnt-common-logs-123456789012"
    error_message = "El bucket de logs debe seguir la convención de nombres."
  }

  assert {
    condition     = keys(module.logs_kms.key_ids) == ["logs"] && local.logs_kms_key == "projects/bnt-common-logs-01/locations/us-central1/keyRings/bnt-common-logs-usc1-kr/cryptoKeys/logs"
    error_message = "El bucket debe cifrarse con la llave propia del proyecto de logs (CMEK)."
  }
}

run "auditoria_de_acceso_a_datos" {
  command = plan

  assert {
    condition     = google_organization_iam_audit_config.this.org_id == "123456789012" && google_organization_iam_audit_config.this.service == "allServices"
    error_message = "La auditoría debe cubrir todos los servicios de la organización."
  }

  assert {
    condition     = toset([for c in google_organization_iam_audit_config.this.audit_log_config : c.log_type]) == toset(["ADMIN_READ", "DATA_READ", "DATA_WRITE"])
    error_message = "Deben registrarse ADMIN_READ, DATA_READ y DATA_WRITE."
  }
}

run "falla_con_org_id_invalido" {
  command = plan

  variables {
    org_id = "organizations/123456789012"
  }

  expect_failures = [var.org_id]
}

run "falla_con_facturacion_invalida" {
  command = plan

  variables {
    billing_account = "abcdef-123456"
  }

  expect_failures = [var.billing_account]
}

run "falla_con_grupo_desconocido" {
  command = plan

  variables {
    group_members = {
      gcp-otro-grupo = ["persona1@example.com"]
    }
  }

  expect_failures = [var.group_members]
}

# Camino seguro (ADR 0028): sin políticas en el primer apply.
run "sin_politicas_si_se_apagan" {
  command = plan

  variables {
    org_policies_enabled = false
  }

  assert {
    condition     = length(module.org_policies.policy_names) == 0
    error_message = "Con org_policies_enabled = false no debe crearse ninguna política."
  }
}

# Alcance mínimo: se deja fuera gcp.resourceLocations y quedan las otras 6.
run "excluye_ubicaciones" {
  command = plan

  variables {
    org_policies_excluded = ["gcp.resourceLocations"]
  }

  assert {
    condition     = length(module.org_policies.policy_names) == 6 && !contains(keys(module.org_policies.policy_names), "gcp.resourceLocations")
    error_message = "Con gcp.resourceLocations excluida deben quedar 6 políticas, sin la de ubicaciones."
  }
}

# Secure by default: la política que ya existe se importa en vez de crearse.
run "importa_politicas_existentes" {
  command = plan

  variables {
    existing_org_policies = ["iam.disableServiceAccountKeyUpload", "iam.allowedPolicyMemberDomains"]
  }

  # El proveedor simulado no importa: se le da el recurso ya existente.
  override_resource {
    target = module.org_policies.google_org_policy_policy.boolean["iam.disableServiceAccountKeyUpload"]
    values = { name = "organizations/123456789012/policies/iam.disableServiceAccountKeyUpload" }
  }

  assert {
    condition     = local.import_boolean == toset(["iam.disableServiceAccountKeyUpload"])
    error_message = "Solo deben importarse las políticas existentes que esta raíz administra."
  }

  assert {
    condition     = length(local.import_deny_all) == 0 && length(local.import_locations) == 0
    error_message = "No hay políticas de lista ni de ubicaciones que importar."
  }
}

run "proyecto_de_logs_con_otro_consecutivo" {
  command = plan

  variables {
    logs_project_sequence = 2
  }

  assert {
    condition     = module.logs_project.project_id == "bnt-common-logs-02"
    error_message = "logs_project_sequence debe cambiar el ID del proyecto de logs."
  }
}

run "falla_con_exclusion_desconocida" {
  command = plan

  variables {
    org_policies_excluded = ["iam.allowedPolicyMemberDomains"]
  }

  expect_failures = [var.org_policies_excluded]
}
