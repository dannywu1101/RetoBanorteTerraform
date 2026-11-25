# Pruebas de la alerta de uso del rol owner por una persona (ADR 0025).
# Proveedor simulado: no tocan GCP, así que NO validan el filtro contra la API
# de Logging; solo que el código declara lo que la decisión pide.

mock_provider "google" {}

override_data {
  target = data.terraform_remote_state.security
  values = { outputs = { kms_keys = { common-usc1 = { gcs = "projects/p/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/gcs" } } } }
}

override_data {
  target = data.google_project.this
  values = { number = "123456789012" }
}

variables {
  project_id         = "bnt-sandbox-test"
  state_bucket       = "bnt-common-tfstate-test"
  cost_center        = "test"
  notification_email = "equipo@example.com"
}

# Sin principal: cualquier usuario humano (correo que no sea de cuenta de
# servicio) que haga una acción de administración.
run "sin_principal_vigila_a_cualquier_humano" {
  command = plan

  assert {
    condition     = length(google_monitoring_alert_policy.owner_usage.conditions) == 1
    error_message = "Una alerta basada en logs admite una sola condición."
  }

  assert {
    condition     = strcontains(google_monitoring_alert_policy.owner_usage.conditions[0].condition_matched_log[0].filter, "log_id(\"cloudaudit.googleapis.com/activity\")")
    error_message = "El filtro debe mirar solo los logs de actividad de administración."
  }

  # Sin el "@" la alerta también vería a los principales internos de GKE
  # (system:serviceaccount:..., system:gke-...), que no tienen correo.
  assert {
    condition     = strcontains(google_monitoring_alert_policy.owner_usage.conditions[0].condition_matched_log[0].filter, "protoPayload.authenticationInfo.principalEmail:\"@\"")
    error_message = "El filtro debe exigir un correo como principal."
  }

  assert {
    condition     = strcontains(google_monitoring_alert_policy.owner_usage.conditions[0].condition_matched_log[0].filter, "NOT protoPayload.authenticationInfo.principalEmail:\"gserviceaccount.com\"")
    error_message = "El filtro debe excluir las cuentas de servicio (pipeline y agentes de Google)."
  }

  assert {
    condition     = !strcontains(google_monitoring_alert_policy.owner_usage.conditions[0].condition_matched_log[0].filter, "principalEmail=\"")
    error_message = "Sin owner_principal_email el filtro no debe fijar un principal."
  }
}

# Un valor vacío (variable de GitHub sin definir) vale lo mismo que null.
run "principal_vacio_es_igual_que_sin_principal" {
  command = plan

  variables {
    owner_principal_email = ""
  }

  assert {
    condition     = !strcontains(google_monitoring_alert_policy.owner_usage.conditions[0].condition_matched_log[0].filter, "principalEmail=\"")
    error_message = "Con owner_principal_email vacío el filtro no debe fijar un principal."
  }
}

run "con_principal_vigila_solo_a_esa_persona" {
  command = plan

  variables {
    owner_principal_email = "persona@example.com"
  }

  assert {
    condition     = strcontains(google_monitoring_alert_policy.owner_usage.conditions[0].condition_matched_log[0].filter, "protoPayload.authenticationInfo.principalEmail=\"persona@example.com\"")
    error_message = "Con owner_principal_email el filtro debe fijar ese principal."
  }

  assert {
    condition     = strcontains(google_monitoring_alert_policy.owner_usage.conditions[0].condition_matched_log[0].filter, "log_id(\"cloudaudit.googleapis.com/activity\")")
    error_message = "Con principal, el filtro sigue mirando solo actividad de administración."
  }
}

run "principal_invalido_se_rechaza" {
  command = plan

  variables {
    owner_principal_email = "no-es-correo"
  }

  expect_failures = [var.owner_principal_email]
}

# Una cuenta de servicio no es "la persona": el filtro la excluiría y la
# alerta nunca sonaría.
run "cuenta_de_servicio_se_rechaza" {
  command = plan

  variables {
    owner_principal_email = "bnt-common-tf-apply@proyecto.iam.gserviceaccount.com"
  }

  expect_failures = [var.owner_principal_email]
}

run "avisa_al_canal_y_respeta_los_limites_de_la_api" {
  command = plan

  assert {
    condition     = length(google_monitoring_alert_policy.owner_usage.notification_channels) == 1
    error_message = "La alerta debe avisar al canal de correo existente cuando hay notification_email."
  }

  assert {
    condition     = google_monitoring_alert_policy.owner_usage.combiner == "OR"
    error_message = "Las alertas basadas en logs usan combiner OR."
  }

  # La API exige notification_rate_limit en las alertas con LogMatch; 5 min y
  # 30 min son los mínimos que acepta.
  assert {
    condition     = google_monitoring_alert_policy.owner_usage.alert_strategy[0].notification_rate_limit[0].period == "300s"
    error_message = "La alerta debe limitar las notificaciones a una cada 5 minutos (mínimo de la API)."
  }

  assert {
    condition     = google_monitoring_alert_policy.owner_usage.alert_strategy[0].auto_close == "1800s"
    error_message = "La alerta debe cerrarse sola a los 30 minutos (mínimo de la API)."
  }

  # Extraer timestamp deja a la alerta sin notificar (documentación de Logging).
  assert {
    condition     = !contains(keys(google_monitoring_alert_policy.owner_usage.conditions[0].condition_matched_log[0].label_extractors), "timestamp")
    error_message = "No se debe extraer timestamp."
  }

  assert {
    condition     = google_monitoring_alert_policy.owner_usage.display_name == "bnt-audit-uso-owner" && google_monitoring_alert_policy.owner_usage.user_labels["managed_by"] == "terraform"
    error_message = "La alerta debe seguir la convención de nombres y etiquetas."
  }
}

run "sin_correo_la_alerta_existe_sin_canal" {
  command = plan

  variables {
    notification_email = null
  }

  assert {
    condition     = length(google_monitoring_alert_policy.owner_usage.notification_channels) == 0
    error_message = "Sin notification_email la alerta existe pero no avisa a nadie (como las demás)."
  }
}
