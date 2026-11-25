# Pruebas de las métricas de logs y alertas de auditoría (CIS GCP v2.0.0,
# controles 2.4 a 2.11). Proveedor simulado: no tocan GCP, así que NO validan
# que los filtros de logs sean correctos contra la API; solo que el código
# declara lo que el control pide.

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
  notification_email = null
}

# Si se quita (o se agrega) un tipo de cambio, esta prueba falla: la lista es
# exacta, una métrica y una alerta por cada control.
run "una_metrica_y_una_alerta_por_control" {
  command = plan

  assert {
    condition = toset(keys(google_logging_metric.audit)) == toset([
      "iam-propietario",      # 2.4
      "auditoria-config",     # 2.5
      "roles-personalizados", # 2.6
      "firewall",             # 2.7
      "rutas",                # 2.8
      "redes-vpc",            # 2.9
      "storage-iam",          # 2.10
      "sql-config",           # 2.11
    ])
    error_message = "Deben existir exactamente las 8 métricas de logs de los controles CIS 2.4 a 2.11."
  }

  assert {
    condition     = length(google_logging_metric.audit) == 8 && length(google_monitoring_alert_policy.audit) == 8
    error_message = "Deben ser 8 métricas y 8 alertas."
  }

  assert {
    condition     = toset(keys(google_monitoring_alert_policy.audit)) == toset(keys(google_logging_metric.audit))
    error_message = "Cada métrica de auditoría debe tener su alerta, con la misma clave."
  }

  # Las 4 alertas de rendimiento no se tocan.
  assert {
    condition     = length(google_monitoring_alert_policy.this) == 4
    error_message = "Las alertas de auditoría no deben mezclarse con las 4 de rendimiento."
  }
}

run "nombres_con_la_convencion" {
  command = plan

  assert {
    condition     = alltrue([for k, m in google_logging_metric.audit : m.name == "bnt-audit-${k}"])
    error_message = "Las métricas deben llamarse bnt-audit-<clave>."
  }

  assert {
    condition     = alltrue([for k, p in google_monitoring_alert_policy.audit : p.display_name == "bnt-audit-${k}"])
    error_message = "Las alertas deben llamarse bnt-audit-<clave>."
  }

  assert {
    condition     = alltrue([for m in google_logging_metric.audit : m.project == "bnt-sandbox-test"])
    error_message = "Las métricas van en el proyecto observado."
  }

  assert {
    condition     = alltrue([for p in google_monitoring_alert_policy.audit : p.user_labels["managed_by"] == "terraform" && p.user_labels["cost_center"] == "test"])
    error_message = "Las alertas deben llevar las etiquetas obligatorias."
  }
}

run "metricas_cuentan_eventos" {
  command = plan

  assert {
    condition = alltrue([for m in google_logging_metric.audit :
      m.metric_descriptor[0].metric_kind == "DELTA" && m.metric_descriptor[0].value_type == "INT64"
    ])
    error_message = "Las métricas deben ser contadores (DELTA, INT64)."
  }

  assert {
    condition     = alltrue([for m in google_logging_metric.audit : length(m.description) > 0])
    error_message = "Cada métrica debe decir qué control cubre."
  }
}

run "cada_alerta_apunta_a_su_metrica" {
  command = plan

  assert {
    condition = alltrue([for k, p in google_monitoring_alert_policy.audit :
      strcontains(p.conditions[0].condition_threshold[0].filter, "metric.type=\"logging.googleapis.com/user/bnt-audit-${k}\"")
    ])
    error_message = "El filtro de cada alerta debe usar la métrica de logs de su misma clave."
  }

  # Monitoring exige resource.type en el filtro de la alerta.
  assert {
    condition = alltrue([for p in google_monitoring_alert_policy.audit :
      strcontains(p.conditions[0].condition_threshold[0].filter, "resource.type=\"")
    ])
    error_message = "El filtro de cada alerta debe restringir resource.type."
  }

  assert {
    condition     = strcontains(google_monitoring_alert_policy.audit["storage-iam"].conditions[0].condition_threshold[0].filter, "resource.type=\"gcs_bucket\"")
    error_message = "La alerta de buckets debe mirar el recurso gcs_bucket."
  }

  assert {
    condition     = strcontains(google_monitoring_alert_policy.audit["sql-config"].conditions[0].condition_threshold[0].filter, "resource.type=\"cloudsql_database\"")
    error_message = "La alerta de Cloud SQL debe mirar el recurso cloudsql_database."
  }

  assert {
    condition     = strcontains(google_monitoring_alert_policy.audit["firewall"].conditions[0].condition_threshold[0].filter, "resource.type=\"global\"")
    error_message = "Los recursos que solo existen en Logging (firewall, rutas, redes, roles, proyecto) llegan a Monitoring como global."
  }

  # Un solo cambio ya dispara la alerta.
  assert {
    condition = alltrue([for p in google_monitoring_alert_policy.audit :
      p.conditions[0].condition_threshold[0].comparison == "COMPARISON_GT" &&
      p.conditions[0].condition_threshold[0].threshold_value == 0
    ])
    error_message = "Las alertas de auditoría deben dispararse con el primer evento (> 0)."
  }
}

run "filtros_de_cada_control" {
  command = plan

  assert {
    condition     = strcontains(google_logging_metric.audit["iam-propietario"].filter, "roles/owner") && strcontains(google_logging_metric.audit["iam-propietario"].filter, "ProjectOwnership")
    error_message = "2.4: el filtro debe mirar altas y bajas de roles/owner."
  }

  assert {
    condition     = strcontains(google_logging_metric.audit["auditoria-config"].filter, "auditConfigDeltas") && strcontains(google_logging_metric.audit["auditoria-config"].filter, "SetIamPolicy")
    error_message = "2.5: el filtro debe mirar cambios en la configuración de auditoría."
  }

  assert {
    condition = alltrue([for m in ["CreateRole", "DeleteRole", "UpdateRole"] :
      strcontains(google_logging_metric.audit["roles-personalizados"].filter, "google.iam.admin.v1.${m}")
    ])
    error_message = "2.6: el filtro debe mirar crear, borrar y actualizar roles propios."
  }

  assert {
    condition = alltrue([for m in ["compute.firewalls.insert", "compute.firewalls.patch", "compute.firewalls.delete"] :
      strcontains(google_logging_metric.audit["firewall"].filter, m)
    ])
    error_message = "2.7: el filtro debe mirar las reglas de firewall clásicas."
  }

  # El repo no usa reglas clásicas sino network firewall policies
  # (modules/firewall): sin esto la alerta no vería ningún cambio real.
  assert {
    condition     = strcontains(google_logging_metric.audit["firewall"].filter, "networkFirewallPolicies")
    error_message = "2.7: el filtro debe incluir las network firewall policies, que es lo que usa el repo."
  }

  assert {
    condition     = strcontains(google_logging_metric.audit["rutas"].filter, "compute.routes.insert") && strcontains(google_logging_metric.audit["rutas"].filter, "compute.routes.delete")
    error_message = "2.8: el filtro debe mirar altas y bajas de rutas."
  }

  assert {
    condition = alltrue([for m in ["insert", "patch", "delete", "addPeering", "removePeering"] :
      strcontains(google_logging_metric.audit["redes-vpc"].filter, "compute.networks.${m}")
    ])
    error_message = "2.9: el filtro debe mirar redes VPC y sus peerings."
  }

  assert {
    condition     = strcontains(google_logging_metric.audit["storage-iam"].filter, "storage.setIamPermissions") && strcontains(google_logging_metric.audit["storage-iam"].filter, "gcs_bucket")
    error_message = "2.10: el filtro debe mirar cambios de permisos en buckets."
  }

  assert {
    condition     = strcontains(google_logging_metric.audit["sql-config"].filter, "cloudsql.instances.update")
    error_message = "2.11: el filtro debe mirar cambios de configuración de Cloud SQL."
  }
}

run "sin_correo_no_avisan" {
  command = plan

  assert {
    condition     = alltrue([for p in google_monitoring_alert_policy.audit : length(p.notification_channels) == 0])
    error_message = "Sin correo no hay canal: las alertas existen pero no avisan."
  }
}

run "con_correo_usan_el_canal_existente" {
  command = plan

  variables {
    notification_email = "equipo@example.com"
  }

  override_resource {
    target          = google_monitoring_notification_channel.email
    override_during = plan
    values          = { id = "projects/p/notificationChannels/1" }
  }

  assert {
    condition     = alltrue([for p in google_monitoring_alert_policy.audit : p.notification_channels == tolist(["projects/p/notificationChannels/1"])])
    error_message = "Las alertas de auditoría deben usar el canal de correo que ya existe en la raíz."
  }

  # No se crea un canal nuevo para estas alertas.
  assert {
    condition     = length(google_monitoring_notification_channel.email) == 1
    error_message = "Debe seguir habiendo un solo canal."
  }
}

run "salida_con_las_metricas" {
  command = plan

  assert {
    condition     = length(output.audit_log_metrics) == 8 && contains(output.audit_log_metrics, "bnt-audit-firewall")
    error_message = "La salida audit_log_metrics debe listar las 8 métricas."
  }
}
