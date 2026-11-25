# Pruebas de 0-bootstrap. Proveedor simulado: no tocan GCP ni necesitan
# credenciales.

mock_provider "google" {}

override_data {
  target = data.google_project.this
  values = { number = "123456789012" }
}

# El email del service agent se conoce hasta el apply (el data source espera a
# que se habiliten las APIs), así que en estas pruebas de plan no se compara.

variables {
  project_id  = "bnt-sandbox-test"
  cost_center = "test"
}

run "bucket_de_estado_seguro" {
  command = plan

  assert {
    condition     = google_storage_bucket.state.name == "bnt-common-tfstate-123456789012"
    error_message = "Por defecto el bucket se nombra con el número de proyecto."
  }

  assert {
    condition     = google_storage_bucket.state.location == "US-CENTRAL1"
    error_message = "El bucket debe estar en us-central1, junto a su llave."
  }

  assert {
    condition     = google_storage_bucket.state.versioning[0].enabled
    error_message = "El bucket debe tener versionado para recuperar estados dañados."
  }

  assert {
    condition     = google_storage_bucket.state.uniform_bucket_level_access && google_storage_bucket.state.public_access_prevention == "enforced"
    error_message = "El bucket debe tener acceso uniforme y bloqueo de acceso público."
  }

  assert {
    condition     = google_storage_bucket.state.labels["managed_by"] == "terraform"
    error_message = "El bucket debe llevar las etiquetas obligatorias."
  }
}

run "estado_cifrado_con_cmek_rotando_cada_90_dias" {
  command = plan

  assert {
    condition     = google_kms_crypto_key.state.rotation_period == "7776000s"
    error_message = "La llave debe rotar cada 90 días (7776000 s)."
  }

  assert {
    condition     = google_kms_key_ring.state.location == "us-central1"
    error_message = "El keyring debe estar en la misma región que el bucket."
  }

  assert {
    condition     = google_kms_crypto_key_iam_member.storage_agent.role == "roles/cloudkms.cryptoKeyEncrypterDecrypter"
    error_message = "El service agent de Storage necesita cifrar y descifrar con la llave."
  }

}

run "apis_declaradas_como_codigo" {
  command = plan

  assert {
    condition     = alltrue([for api in ["compute.googleapis.com", "dns.googleapis.com", "servicenetworking.googleapis.com", "sts.googleapis.com", "cloudkms.googleapis.com"] : contains(keys(google_project_service.this), api)])
    error_message = "Deben declararse las APIs de red, KMS y WIF."
  }

  assert {
    condition     = alltrue([for s in google_project_service.this : s.disable_on_destroy == false])
    error_message = "Destruir esta etapa no debe apagar APIs que usan otras etapas."
  }
}

run "wif_solo_acepta_el_repositorio" {
  command = plan

  assert {
    condition     = startswith(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.repository_id == '1451926069' && assertion.repository_owner_id == '163672449' && ")
    error_message = "El proveedor WIF debe rechazar tokens de otros repositorios (por ID)."
  }

  assert {
    condition     = strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.sub == 'repo:dannywu1101@163672449/RetoBanorteTerraform@1451926069:ref:refs/heads/main'") && strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.sub == 'repo:dannywu1101@163672449/RetoBanorteTerraform@1451926069:pull_request'")
    error_message = "El proveedor WIF solo debe aceptar pushes a main y pull requests."
  }

  assert {
    condition     = google_iam_workload_identity_pool_provider.github.oidc[0].issuer_uri == "https://token.actions.githubusercontent.com"
    error_message = "El emisor debe ser el OIDC de GitHub Actions."
  }
}

run "apply_solo_desde_main_y_plan_desde_cualquier_rama" {
  command = plan

  assert {
    condition     = alltrue([for m in google_service_account_iam_member.apply_wif : endswith(m.member, "@refs/heads/main") && strcontains(m.member, "/attribute.actor_ref/")])
    error_message = "La cuenta de apply solo debe poder usarse desde la rama main y por actor."
  }

  assert {
    condition     = toset(keys(google_service_account_iam_member.apply_wif)) == toset(["dannywu1101", "gmonmarr", "mcardenas3"])
    error_message = "Solo los usuarios del equipo pueden disparar un apply."
  }

  assert {
    condition     = endswith(google_service_account_iam_member.plan_wif.member, "/attribute.repository/dannywu1101/RetoBanorteTerraform")
    error_message = "La cuenta de plan la puede usar cualquier workflow del repositorio."
  }

  assert {
    condition     = google_storage_bucket_iam_member.plan_state.role == "roles/storage.objectViewer"
    error_message = "La cuenta de plan solo debe poder leer el estado."
  }

  assert {
    condition     = google_storage_bucket_iam_member.apply_state.role == "roles/storage.objectAdmin"
    error_message = "La cuenta de apply debe poder escribir el estado y el lock."
  }
}

run "minimo_privilegio" {
  command = plan

  assert {
    condition     = length(setintersection(toset(keys(google_project_iam_member.apply)), toset(["roles/owner", "roles/editor"]))) == 0
    error_message = "La cuenta de apply no debe tener owner ni editor."
  }

  assert {
    condition     = !contains(keys(google_project_iam_member.plan), "roles/viewer") && contains(keys(google_project_iam_member.plan), "roles/compute.viewer")
    error_message = "La cuenta de plan debe usar roles de lectura específicos, no roles/viewer."
  }

  assert {
    condition     = length(google_storage_bucket_iam_member.admins) == 0 && length(google_kms_crypto_key_iam_member.admins) == 0
    error_message = "Sin grupos definidos no debe darse acceso administrativo a nadie."
  }
}

# CIS 2.1: auditoría para todos los servicios y todos los usuarios. Incluye a
# Cloud Storage, así que sigue cubriendo quién leyó el estado (ADR 0005).
run "auditoria_para_todos_los_servicios" {
  command = plan

  assert {
    condition     = google_project_iam_audit_config.all_services.service == "allServices"
    error_message = "La auditoría debe cubrir todos los servicios del proyecto (CIS 2.1)."
  }

  assert {
    condition     = toset([for c in google_project_iam_audit_config.all_services.audit_log_config : c.log_type]) == toset(["ADMIN_READ", "DATA_READ", "DATA_WRITE"])
    error_message = "Deben registrarse ADMIN_READ, DATA_READ y DATA_WRITE."
  }

  assert {
    condition     = alltrue([for c in google_project_iam_audit_config.all_services.audit_log_config : length(coalesce(c.exempted_members, [])) == 0])
    error_message = "Ningún usuario puede quedar exento de la auditoría (CIS 2.1)."
  }
}

# El interruptor para bajar el volumen: se puede quitar un tipo, a sabiendas
# de que deja de cumplirse CIS 2.1.
run "auditoria_con_menos_tipos_de_log" {
  command = plan

  variables {
    audit_log_types = ["ADMIN_READ", "DATA_WRITE"]
  }

  assert {
    condition     = toset([for c in google_project_iam_audit_config.all_services.audit_log_config : c.log_type]) == toset(["ADMIN_READ", "DATA_WRITE"])
    error_message = "Solo deben registrarse los tipos pedidos en audit_log_types."
  }

  assert {
    condition     = google_project_iam_audit_config.all_services.service == "allServices"
    error_message = "Con menos tipos la auditoría sigue cubriendo todos los servicios."
  }
}

run "falla_con_tipo_de_log_desconocido" {
  command = plan

  variables {
    audit_log_types = ["DATA_READ", "TODO"]
  }

  expect_failures = [var.audit_log_types]
}

run "falla_sin_tipos_de_log" {
  command = plan

  variables {
    audit_log_types = []
  }

  expect_failures = [var.audit_log_types]
}

run "permisos_a_grupos" {
  command = plan

  variables {
    state_admin_groups = ["gcp-red-admins@example.com"]
    kms_admin_groups   = ["gcp-seguridad-admins@example.com"]
  }

  assert {
    condition     = google_storage_bucket_iam_member.admins["gcp-red-admins@example.com"].member == "group:gcp-red-admins@example.com"
    error_message = "Los permisos del bucket deben ir a grupos."
  }

  assert {
    condition     = google_kms_crypto_key_iam_member.admins["gcp-seguridad-admins@example.com"].member == "group:gcp-seguridad-admins@example.com"
    error_message = "Los permisos de la llave deben ir a grupos."
  }
}

run "falla_con_editor_en_la_cuenta_de_apply" {
  command = plan

  variables {
    apply_sa_roles = ["roles/editor"]
  }

  expect_failures = [var.apply_sa_roles]
}

# CIS 1.6 y 1.8: ni Service Account User ni Token Creator a nivel de proyecto.
# La cuenta de apply recibe Service Account User solo sobre cada cuenta que
# 5-workloads crea (modules/gke, llm-server y cloud-run).
run "cuenta_de_apply_sin_service_account_user_de_proyecto" {
  command = plan

  assert {
    condition     = length(setintersection(toset(keys(google_project_iam_member.apply)), toset(["roles/iam.serviceAccountUser", "roles/iam.serviceAccountTokenCreator"]))) == 0
    error_message = "La cuenta de apply no debe tener Service Account User ni Token Creator a nivel de proyecto (CIS 1.6 y 1.8)."
  }

  assert {
    condition     = contains(keys(google_project_iam_member.apply), "roles/iam.serviceAccountAdmin")
    error_message = "La cuenta de apply necesita serviceAccountAdmin para crear las cuentas y darse Service Account User sobre cada una."
  }
}

run "falla_con_service_account_user_de_proyecto_en_apply" {
  command = plan

  variables {
    apply_sa_roles = ["roles/iam.serviceAccountUser"]
  }

  expect_failures = [var.apply_sa_roles]
}

run "falla_con_token_creator_de_proyecto_en_apply" {
  command = plan

  variables {
    apply_sa_roles = ["roles/iam.serviceAccountTokenCreator"]
  }

  expect_failures = [var.apply_sa_roles]
}

run "falla_con_rotacion_mayor_a_90_dias" {
  command = plan

  variables {
    key_rotation_period = "31536000s" # 365 días
  }

  expect_failures = [var.key_rotation_period]
}

run "falla_con_repositorio_mal_escrito" {
  command = plan

  variables {
    github_repository = "RetoBanorteTerraform"
  }

  expect_failures = [var.github_repository]
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    region = "europe-west1"
  }

  expect_failures = [var.region]
}

run "falla_con_viewer_en_la_cuenta_de_plan" {
  command = plan

  variables {
    plan_sa_roles = ["roles/viewer"]
  }

  expect_failures = [var.plan_sa_roles]
}

run "falla_sin_usuarios_para_apply" {
  command = plan

  variables {
    apply_actors = []
  }

  expect_failures = [var.apply_actors]
}

run "rol_propio_de_plan_solo_lectura" {
  command = plan

  assert {
    condition     = alltrue([for p in google_project_iam_custom_role.plan_extra_reader.permissions : can(regex("\\.(get|list|getIamPolicy|getConsumerConfig|getVpcServiceControls|listPeeredDnsDomains)$", p))])
    error_message = "El rol propio de la cuenta de plan solo debe tener permisos de lectura."
  }
}

run "admin_de_iam_limitado_a_roles_de_cargas" {
  command = plan

  assert {
    condition     = google_project_iam_member.apply_limited_iam_admin.role == "roles/resourcemanager.projectIamAdmin"
    error_message = "La cuenta de apply necesita projectIamAdmin para 5-workloads."
  }

  assert {
    condition     = strcontains(google_project_iam_member.apply_limited_iam_admin.condition[0].expression, "modifiedGrantsByRole") && !strcontains(google_project_iam_member.apply_limited_iam_admin.condition[0].expression, "roles/owner")
    error_message = "projectIamAdmin debe estar limitado por condición y nunca permitir otorgar owner."
  }
}

run "cuenta_de_build_sin_llaves_y_solo_desde_main" {
  command = plan

  assert {
    condition     = google_service_account.build.account_id == "bnt-common-build"
    error_message = "Debe existir la cuenta del pipeline de build."
  }

  assert {
    condition     = toset(keys(google_service_account_iam_member.build_wif)) == toset(var.apply_actors)
    error_message = "Solo los usuarios de apply_actors pueden usar la cuenta de build."
  }

  assert {
    condition     = alltrue([for m in google_service_account_iam_member.build_wif : endswith(m.member, "@refs/heads/main") && m.role == "roles/iam.workloadIdentityUser"])
    error_message = "La cuenta de build solo se puede usar desde la rama principal."
  }

  assert {
    condition     = toset(keys(google_project_iam_member.build)) == toset(["roles/containeranalysis.occurrences.editor"])
    error_message = "A nivel de proyecto la cuenta de build solo puede registrar firmas; el resto de sus permisos son por recurso (2-security)."
  }
}

run "pipeline_puede_administrar_el_repositorio_de_imagenes" {
  command = plan

  assert {
    condition     = contains(keys(google_project_iam_member.apply), "roles/artifactregistry.admin") && contains(keys(google_project_iam_member.plan), "roles/artifactregistry.reader")
    error_message = "apply debe poder crear el repositorio de imágenes y plan leerlo."
  }
}

run "cuenta_de_despliegue_sin_llaves_y_solo_desde_main" {
  command = plan

  assert {
    condition     = google_service_account.deploy.account_id == "bnt-common-deploy"
    error_message = "Debe existir la cuenta del pipeline de despliegue."
  }

  assert {
    condition     = toset(keys(google_service_account_iam_member.deploy_wif)) == toset(var.apply_actors)
    error_message = "Solo los usuarios de apply_actors pueden usar la cuenta de despliegue."
  }

  assert {
    condition     = alltrue([for m in google_service_account_iam_member.deploy_wif : endswith(m.member, "@refs/heads/main") && m.role == "roles/iam.workloadIdentityUser"])
    error_message = "La cuenta de despliegue solo se puede usar desde la rama principal."
  }

  assert {
    condition     = toset(keys(google_project_iam_member.deploy)) == toset(["roles/container.developer"])
    error_message = "La cuenta de despliegue solo puede desplegar cargas en GKE; no administra clústeres ni IAM."
  }
}

run "pipeline_puede_administrar_la_fleet" {
  command = plan

  assert {
    condition     = contains(keys(google_project_iam_member.apply), "roles/gkehub.admin") && contains(keys(google_project_iam_member.plan), "roles/gkehub.viewer")
    error_message = "apply debe poder registrar clústeres y configurar Config Sync, y plan leerlo."
  }
}

run "pipeline_puede_crear_la_vm_del_servidor_llm" {
  command = plan

  assert {
    condition     = contains(keys(google_project_iam_member.apply), "roles/compute.instanceAdmin.v1")
    error_message = "La cuenta de apply necesita administrar VM para el servidor LLM (ADR 0015)."
  }

  assert {
    condition     = !contains(keys(google_project_iam_member.apply), "roles/compute.admin")
    error_message = "No se usa compute.admin: bastan los roles específicos de red, firewall y VM."
  }
}

run "pipeline_puede_administrar_memorystore_y_cloud_run" {
  command = plan

  assert {
    condition     = contains(keys(google_project_iam_member.apply), "roles/redis.admin") && contains(keys(google_project_iam_member.apply), "roles/run.admin")
    error_message = "La cuenta de apply necesita administrar Memorystore y Cloud Run."
  }

  assert {
    condition     = contains(keys(google_project_iam_member.plan), "roles/redis.viewer") && contains(keys(google_project_iam_member.plan), "roles/run.viewer")
    error_message = "La cuenta de plan necesita leer Memorystore y Cloud Run."
  }

  assert {
    condition     = !contains(keys(google_project_iam_member.plan), "roles/redis.admin")
    error_message = "La cuenta de plan no debe poder leer la contraseña de Redis (ADR 0017)."
  }
}
