# Presupuesto mensual con alertas de gasto (ADR 0027). APAGADO por defecto:
# `budget_enabled = false` no crea nada y el plan del CI no cambia.
#
# POR QUÉ APAGADO: crear un presupuesto pide permisos sobre la CUENTA DE
# FACTURACIÓN (billing.budgets.create, por ejemplo con roles/billing.costsManager
# sobre esa cuenta), no sobre el proyecto. Las cuentas del pipeline no los
# tienen y no se les van a dar. Está como código para que, cuando el dueño de la
# cuenta decida, el presupuesto se cree sin escribir nada nuevo. Detalle en el
# ADR 0027 (permisos, fuentes y quién tendría que darlos).
#
# Usa el canal de correo que ya existe en main.tf (local.channels); no crea
# otro. Los presupuestos no admiten etiquetas, por eso no lleva `labels`.
#
# SIN CONFIRMAR CONTRA GCP: las pruebas usan un proveedor simulado; el recurso
# nunca se aplicó.

# TODO(equipo): ID de la cuenta de facturación (formato XXXXXX-XXXXXX-XXXXXX).
# No se escribe en el repo ni se imprime: la variable es sensible. Obligatoria
# solo si budget_enabled = true.
variable "billing_account" {
  description = "ID de la cuenta de facturación donde se crea el presupuesto. Solo hace falta con budget_enabled = true."
  type        = string
  default     = null
  sensitive   = true

  validation {
    condition     = var.billing_account == null || can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "billing_account debe tener el formato XXXXXX-XXXXXX-XXXXXX (letras A-F mayúsculas y dígitos)."
  }

  validation {
    condition     = !var.budget_enabled || var.billing_account != null
    error_message = "Con budget_enabled = true hay que indicar billing_account."
  }
}

# TODO(equipo): monto mensual. No hay valor por defecto a propósito: es una
# decisión de presupuesto, no técnica. La moneda no se fija en el código: la
# API usa la de la cuenta de facturación.
variable "budget_monthly_amount" {
  description = "Monto mensual del presupuesto, en unidades enteras de la moneda de la cuenta de facturación. Solo hace falta con budget_enabled = true."
  type        = number
  default     = null

  validation {
    condition     = var.budget_monthly_amount == null || (var.budget_monthly_amount > 0 && var.budget_monthly_amount == floor(var.budget_monthly_amount))
    error_message = "budget_monthly_amount debe ser un número entero mayor que 0."
  }

  validation {
    condition     = !var.budget_enabled || var.budget_monthly_amount != null
    error_message = "Con budget_enabled = true hay que indicar budget_monthly_amount."
  }
}

# Interruptor. Encenderlo sin que la cuenta de apply tenga los permisos sobre la
# cuenta de facturación hace fallar el apply con 403 (ADR 0027).
variable "budget_enabled" {
  description = "true = crea el presupuesto con alertas. Pide permisos sobre la cuenta de facturación que las cuentas del pipeline no tienen (ADR 0027)."
  type        = bool
  default     = false
}

locals {
  # Umbrales del gasto real (1.0 = 100 % del monto).
  budget_thresholds = [0.5, 0.9, 1.0]
}

resource "google_billing_budget" "this" {
  count = var.budget_enabled ? 1 : 0

  billing_account = var.billing_account
  display_name    = "bnt-common-presupuesto-mensual"

  amount {
    specified_amount {
      units = tostring(var.budget_monthly_amount)
    }
  }

  # Solo el gasto de este proyecto (el filtro pide el número, no el ID).
  budget_filter {
    projects = ["projects/${data.google_project.this.number}"]
  }

  dynamic "threshold_rules" {
    for_each = local.budget_thresholds

    content {
      threshold_percent = threshold_rules.value
      spend_basis       = "CURRENT_SPEND"
    }
  }

  # Sin correo del equipo no hay canal: la regla no se declara (lista vacía) y
  # el aviso llega solo a los administradores de la cuenta de facturación.
  dynamic "all_updates_rule" {
    for_each = length(local.channels) > 0 ? [1] : []

    content {
      monitoring_notification_channels = local.channels
    }
  }
}
