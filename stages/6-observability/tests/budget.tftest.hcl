# Pruebas del presupuesto con alertas (ADR 0027). Proveedor simulado: no tocan
# GCP, así que NO validan que la API de Billing Budgets acepte la definición ni
# que la cuenta de apply tenga permiso sobre la cuenta de facturación (hoy no
# lo tiene); solo que el código declara lo que la decisión pide.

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

# Sin tocar nada del presupuesto (así corre el pipeline): no crea nada.
run "apagado_por_defecto_no_crea_nada" {
  command = plan

  assert {
    condition     = length(google_billing_budget.this) == 0
    error_message = "Con budget_enabled = false no debe existir el presupuesto."
  }

  assert {
    condition     = output.budget_name == null
    error_message = "Apagado, la salida budget_name debe ser null."
  }
}

# Apagado, aunque alguien deje datos puestos, tampoco crea nada.
run "apagado_con_datos_puestos_no_crea_nada" {
  command = plan

  variables {
    budget_enabled        = false
    billing_account       = "AAAAAA-BBBBBB-CCCCCC"
    budget_monthly_amount = 100
  }

  assert {
    condition     = length(google_billing_budget.this) == 0
    error_message = "El interruptor apagado manda sobre los demás datos."
  }
}

run "encendido_crea_un_presupuesto" {
  command = plan

  variables {
    budget_enabled        = true
    billing_account       = "AAAAAA-BBBBBB-CCCCCC"
    budget_monthly_amount = 500
  }

  assert {
    condition     = length(google_billing_budget.this) == 1
    error_message = "Encendido debe crear exactamente un presupuesto."
  }

  assert {
    condition     = google_billing_budget.this[0].amount[0].specified_amount[0].units == "500"
    error_message = "El monto mensual debe salir de budget_monthly_amount."
  }

  # La moneda no se comprueba: currency_code es un atributo calculado y con el
  # proveedor simulado no se conoce en el plan. El código no lo fija; la API
  # usa la moneda de la cuenta de facturación.

  assert {
    condition     = google_billing_budget.this[0].budget_filter[0].projects == toset(["projects/123456789012"])
    error_message = "El presupuesto debe filtrar por el número del proyecto."
  }

  assert {
    condition     = toset([for r in google_billing_budget.this[0].threshold_rules : r.threshold_percent]) == toset([0.5, 0.9, 1])
    error_message = "Los umbrales deben ser 50, 90 y 100 %."
  }

  assert {
    condition     = alltrue([for r in google_billing_budget.this[0].threshold_rules : r.spend_basis == "CURRENT_SPEND"])
    error_message = "Los umbrales miden el gasto real, no el pronóstico."
  }

  assert {
    condition     = length(google_billing_budget.this[0].all_updates_rule) == 1
    error_message = "Con correo de equipo debe haber regla de notificación."
  }

  assert {
    condition     = length(google_billing_budget.this[0].all_updates_rule[0].monitoring_notification_channels) == 1
    error_message = "Debe reusar el canal de correo de observabilidad, no crear otro."
  }

  # Los administradores de la cuenta de facturación siguen recibiendo el aviso:
  # sin fijar (null) la API usa false.
  assert {
    condition     = google_billing_budget.this[0].all_updates_rule[0].disable_default_iam_recipients != true
    error_message = "No se deben apagar los destinatarios por defecto."
  }

  assert {
    condition     = length(google_monitoring_notification_channel.email) == 1
    error_message = "El presupuesto no debe crear canales de correo adicionales."
  }
}

run "encendido_sin_correo_no_declara_notificacion_por_canal" {
  command = plan

  variables {
    budget_enabled        = true
    billing_account       = "AAAAAA-BBBBBB-CCCCCC"
    budget_monthly_amount = 500
    notification_email    = null
  }

  assert {
    condition     = length(google_billing_budget.this) == 1
    error_message = "Sin correo el presupuesto igual se crea (avisa a los administradores de la cuenta)."
  }

  assert {
    condition     = length(google_billing_budget.this[0].all_updates_rule) == 0
    error_message = "Sin canal no debe haber all_updates_rule con lista vacía."
  }
}

run "encendido_sin_cuenta_de_facturacion_falla" {
  command = plan

  variables {
    budget_enabled        = true
    budget_monthly_amount = 500
  }

  expect_failures = [var.billing_account]
}

run "encendido_sin_monto_falla" {
  command = plan

  variables {
    budget_enabled  = true
    billing_account = "AAAAAA-BBBBBB-CCCCCC"
  }

  expect_failures = [var.budget_monthly_amount]
}

run "cuenta_de_facturacion_con_formato_invalido_falla" {
  command = plan

  variables {
    billing_account = "no-es-una-cuenta"
  }

  expect_failures = [var.billing_account]
}

run "monto_cero_falla" {
  command = plan

  variables {
    budget_monthly_amount = 0
  }

  expect_failures = [var.budget_monthly_amount]
}

run "monto_negativo_falla" {
  command = plan

  variables {
    budget_monthly_amount = -10
  }

  expect_failures = [var.budget_monthly_amount]
}

run "monto_con_decimales_falla" {
  command = plan

  variables {
    budget_monthly_amount = 10.5
  }

  expect_failures = [var.budget_monthly_amount]
}
