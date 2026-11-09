# Firewall de una VPC: niega todo por defecto y abre solo lo indispensable.
# Las mismas reglas se aplican de una de dos formas:
#   - política de red sobre la VPC (funciona sin permisos de organización), o
#   - política jerárquica sobre la carpeta (cuando tengamos acceso a la org).

locals {
  name_prefix = "bnt-${var.env}-net"

  # Rangos fijos de Google, documentados públicamente.
  iap_ranges          = ["35.235.240.0/20"]                 # túneles TCP de IAP
  health_check_ranges = ["35.191.0.0/16", "130.211.0.0/22"] # sondas de los balanceadores

  # Prioridad menor = se evalúa antes. El deny entre entornos va primero para que
  # ninguna regla posterior pueda abrirlo por accidente.
  base_rules = {
    deny-other-envs = {
      priority    = 500
      action      = "deny"
      description = "Aislamiento: niega el ingreso desde los otros entornos"
      src_ranges  = var.other_env_cidrs
      layer4      = [{ protocol = "all", ports = [] }]
    }
    allow-iap-admin = {
      priority    = 1000
      action      = "allow"
      description = "Acceso administrativo por IAP (SSH y RDP), sin VPN ni IP publica"
      src_ranges  = local.iap_ranges
      layer4      = [{ protocol = "tcp", ports = ["22", "3389"] }]
    }
    allow-health-checks = {
      priority    = 1100
      action      = "allow"
      description = "Sondas de salud de los balanceadores de Google"
      src_ranges  = local.health_check_ranges
      layer4      = [{ protocol = "tcp", ports = [] }]
    }
    allow-internal = {
      priority    = 2000
      action      = "allow"
      description = "Trafico interno del propio entorno"
      src_ranges  = var.internal_cidrs
      layer4      = [{ protocol = "all", ports = [] }]
    }
    allow-onprem = {
      priority    = 3000
      action      = "allow"
      description = "Oficinas y datacenter: solo los puertos definidos por variable"
      src_ranges  = var.onprem_cidrs
      layer4      = var.onprem_allowed_ports
    }
    deny-all-ingress = {
      priority    = 2000000000
      action      = "deny"
      description = "Niega todo lo que no se permitio antes"
      src_ranges  = ["0.0.0.0/0"]
      layer4      = [{ protocol = "all", ports = [] }]
    }
  }

  # Una regla sin orígenes o sin puertos no tiene sentido: se omite
  # (p. ej. allow-onprem mientras no se definan puertos).
  rules = {
    for name, r in merge(local.base_rules, var.extra_ingress_rules) : name => r
    if length(r.src_ranges) > 0 && length(r.layer4) > 0
  }

  network_rules      = var.use_hierarchical_policy ? {} : local.rules
  hierarchical_rules = var.use_hierarchical_policy ? local.rules : {}
}

# --- Opción 1: política de red sobre la VPC ---

resource "google_compute_network_firewall_policy" "this" {
  count = var.use_hierarchical_policy ? 0 : 1

  project     = var.project_id
  name        = "${local.name_prefix}-fw-policy"
  description = "Reglas base de ${var.env}: deny-all por defecto"
}

resource "google_compute_network_firewall_policy_association" "this" {
  count = var.use_hierarchical_policy ? 0 : 1

  project           = var.project_id
  name              = "${local.name_prefix}-fw-assoc"
  firewall_policy   = google_compute_network_firewall_policy.this[0].name
  attachment_target = var.network_id
}

resource "google_compute_network_firewall_policy_rule" "this" {
  for_each = local.network_rules

  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.this[0].name
  rule_name       = "${local.name_prefix}-${each.key}"
  description     = each.value.description
  priority        = each.value.priority
  direction       = "INGRESS"
  action          = each.value.action
  enable_logging  = var.enable_logging

  match {
    src_ip_ranges = each.value.src_ranges

    dynamic "layer4_configs" {
      for_each = each.value.layer4
      content {
        ip_protocol = layer4_configs.value.protocol
        ports       = length(layer4_configs.value.ports) > 0 ? layer4_configs.value.ports : null
      }
    }
  }
}

# --- Opción 2: política jerárquica sobre la carpeta del entorno ---
# Se evalúa antes que cualquier regla de las VPC y los proyectos no pueden saltársela.

resource "google_compute_firewall_policy" "this" {
  count = var.use_hierarchical_policy ? 1 : 0

  parent      = var.folder_id
  short_name  = "${local.name_prefix}-fw-policy"
  description = "Reglas base de ${var.env}: deny-all por defecto"
}

resource "google_compute_firewall_policy_association" "this" {
  count = var.use_hierarchical_policy ? 1 : 0

  name              = "${local.name_prefix}-fw-assoc"
  firewall_policy   = google_compute_firewall_policy.this[0].id
  attachment_target = var.folder_id
}

resource "google_compute_firewall_policy_rule" "this" {
  for_each = local.hierarchical_rules

  firewall_policy = google_compute_firewall_policy.this[0].id
  description     = each.value.description
  priority        = each.value.priority
  direction       = "INGRESS"
  action          = each.value.action
  enable_logging  = var.enable_logging

  # Limita la regla a esta VPC aunque la política cuelgue de toda la carpeta.
  target_resources = [var.network_id]

  match {
    src_ip_ranges = each.value.src_ranges

    dynamic "layer4_configs" {
      for_each = each.value.layer4
      content {
        ip_protocol = layer4_configs.value.protocol
        ports       = length(layer4_configs.value.ports) > 0 ? layer4_configs.value.ports : null
      }
    }
  }
}
