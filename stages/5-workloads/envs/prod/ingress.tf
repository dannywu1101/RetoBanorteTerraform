variable "public_ingress" {
  description = "Dominio público y NEGs zonales de GKE para el balanceador HTTPS global. Null deja el ingreso apagado."
  type = object({
    domain        = string
    zonal_neg_ids = set(string)
  })
  default = null

  validation {
    condition = var.public_ingress == null ? true : (
      can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]$", var.public_ingress.domain)) &&
      length(var.public_ingress.zonal_neg_ids) > 0 &&
      alltrue([for id in var.public_ingress.zonal_neg_ids : can(regex("^(https://www\\.googleapis\\.com/compute/v1/)?projects/[^/]+/zones/(us-central1|us-east4)-[a-z]/networkEndpointGroups/[^/]+$", id))])
    )
    error_message = "public_ingress necesita un dominio sin punto final y al menos un NEG zonal de GKE en us-central1 o us-east4."
  }
}

locals {
  public_ingress_count = var.public_ingress == null ? 0 : 1
  public_ingress_name  = "bnt-prod-app-public"
}

module "cloud_armor" {
  source = "../../../../modules/cloud-armor"
  count  = local.public_ingress_count

  project_id = local.project_id
  env        = local.env
}

resource "google_compute_global_address" "public" {
  count   = local.public_ingress_count
  project = local.project_id
  name    = "${local.public_ingress_name}-ip"
  labels  = local.labels
}

resource "google_compute_health_check" "public" {
  count   = local.public_ingress_count
  project = local.project_id
  name    = "${local.public_ingress_name}-hc"

  http_health_check {
    port_specification = "USE_SERVING_PORT"
    request_path       = "/"
  }
}

resource "google_compute_backend_service" "public" {
  count                 = local.public_ingress_count
  project               = local.project_id
  name                  = "${local.public_ingress_name}-be"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTP"
  health_checks         = [google_compute_health_check.public[0].id]
  security_policy       = module.cloud_armor[0].policy_self_link

  dynamic "backend" {
    for_each = var.public_ingress.zonal_neg_ids
    content {
      group                 = backend.value
      balancing_mode        = "RATE"
      max_rate_per_endpoint = 100
    }
  }

  log_config {
    enable      = true
    sample_rate = 1.0
  }
}

resource "google_compute_url_map" "public" {
  count           = local.public_ingress_count
  project         = local.project_id
  name            = "${local.public_ingress_name}-map"
  default_service = google_compute_backend_service.public[0].id
}

resource "google_compute_managed_ssl_certificate" "public" {
  count   = local.public_ingress_count
  project = local.project_id
  name    = "${local.public_ingress_name}-cert-${substr(sha256(var.public_ingress.domain), 0, 12)}"

  managed {
    domains = [var.public_ingress.domain]
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_ssl_policy" "public" {
  count           = local.public_ingress_count
  project         = local.project_id
  name            = "${local.public_ingress_name}-tls"
  min_tls_version = "TLS_1_2"
  profile         = "MODERN"
}

resource "google_compute_target_https_proxy" "public" {
  count            = local.public_ingress_count
  project          = local.project_id
  name             = "${local.public_ingress_name}-proxy"
  url_map          = google_compute_url_map.public[0].id
  ssl_certificates = [google_compute_managed_ssl_certificate.public[0].id]
  ssl_policy       = google_compute_ssl_policy.public[0].id
}

resource "google_compute_global_forwarding_rule" "public" {
  count                 = local.public_ingress_count
  project               = local.project_id
  name                  = "${local.public_ingress_name}-https"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.public[0].address
  target                = google_compute_target_https_proxy.public[0].id
  port_range            = "443"
  labels                = local.labels
}

output "public_ingress_ip" {
  description = "IP pública que debe configurarse en el registro A del dominio. Null con el ingreso apagado."
  value       = one(google_compute_global_address.public[*].address)
}

resource "google_monitoring_uptime_check_config" "public" {
  count        = local.public_ingress_count
  project      = local.project_id
  display_name = "${local.public_ingress_name}-uptime"
  timeout      = "10s"
  period       = "60s"
  user_labels  = local.labels

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = local.project_id
      host       = var.public_ingress.domain
    }
  }

  http_check {
    use_ssl      = true
    validate_ssl = true
    port         = 443
    path         = "/"
  }

  depends_on = [google_compute_global_forwarding_rule.public]
}
