# Balanceador interno de aplicación (L7, regional): paso 3 del recorrido de una
# solicitud. Sin IP pública: la IP vive en una subred privada del spoke.
#
# Qué no hace este módulo (lo resuelve quien lo llama):
#   - La subred proxy-only la crea network-spoke; aquí solo se comprueba.
#   - Los NEG de los backends: los crea el controlador de GKE (zonales) o
#     5-workloads (serverless). Aquí entran por ID.
#   - Las reglas de firewall. El firewall de la VPC (módulo firewall) debe
#     permitir, con extra_ingress_rules desde stages/3-networks, la subred
#     proxy-only hacia el puerto de los backends. Los health checks ya los cubre
#     la regla base allow-health-checks.
#   - No hay CMEK porque el balanceador no guarda datos; sus logs van a Cloud
#     Logging.
#
# DEUDA (Certificate Manager): para usar HTTPS falta, en 0-bootstrap, habilitar
# certificatemanager.googleapis.com y dar roles/certificatemanager.editor a la
# cuenta de apply. Además, certificado y dominio siguen pendientes de Banorte.

locals {
  prefix = "bnt-${var.env}-${var.name}-ilb"

  zonal = var.backend_type == "zonal_neg"

  # Un listener por protocolo habilitado. El HTTPS solo existe con certificados.
  listeners = merge(
    length(var.https_certificates) > 0 ? { https = "443" } : {},
    var.allow_plain_http ? { http = "80" } : {},
  )
}

# IP privada reservada, para que no cambie si se recrea una regla de reenvío.
# SHARED_LOADBALANCER_VIP permite que los listeners 80 y 443 compartan la IP.
resource "google_compute_address" "this" {
  project      = var.project_id
  name         = "${local.prefix}-ip"
  region       = var.region
  subnetwork   = var.subnetwork
  address_type = "INTERNAL"
  address      = var.ip_address
  purpose      = "SHARED_LOADBALANCER_VIP"
  labels       = var.labels
}

# Solo los NEG zonales se sondean; los serverless no admiten health check.
resource "google_compute_region_health_check" "this" {
  count = local.zonal ? 1 : 0

  project = var.project_id
  name    = "${local.prefix}-hc"
  region  = var.region

  http_health_check {
    port         = var.health_check.port
    request_path = var.health_check.request_path
  }

  log_config {
    enable = true
  }
}

resource "google_compute_region_backend_service" "this" {
  project               = var.project_id
  name                  = "${local.prefix}-bes"
  region                = var.region
  load_balancing_scheme = "INTERNAL_MANAGED"
  protocol              = var.backend_protocol
  timeout_sec           = var.timeout_sec
  health_checks         = local.zonal ? [google_compute_region_health_check.this[0].id] : null

  dynamic "backend" {
    for_each = var.backends
    content {
      group = backend.value.group

      # Los NEG serverless no admiten modo de balanceo ni capacidad.
      balancing_mode        = local.zonal ? "RATE" : null
      max_rate_per_endpoint = local.zonal ? backend.value.max_rate_per_endpoint : null
    }
  }

  log_config {
    enable      = true
    sample_rate = var.log_sample_rate
  }

  # La subred proxy-only debe existir antes de que el balanceador reciba tráfico.
  depends_on = [terraform_data.proxy_only_ready]
}

# Marca de orden: encadena el despliegue a la subred proxy-only que recibe el
# módulo, sin crearla.
resource "terraform_data" "proxy_only_ready" {
  input = var.proxy_only_subnet.id
}

resource "google_compute_region_url_map" "this" {
  project         = var.project_id
  name            = "${local.prefix}-um"
  region          = var.region
  default_service = google_compute_region_backend_service.this.id
}

resource "google_compute_region_target_https_proxy" "this" {
  count = contains(keys(local.listeners), "https") ? 1 : 0

  project                          = var.project_id
  name                             = "${local.prefix}-https-px"
  region                           = var.region
  url_map                          = google_compute_region_url_map.this.id
  certificate_manager_certificates = var.https_certificates
  ssl_policy                       = var.ssl_policy
}

resource "google_compute_region_target_http_proxy" "this" {
  count = contains(keys(local.listeners), "http") ? 1 : 0

  project = var.project_id
  name    = "${local.prefix}-http-px"
  region  = var.region
  url_map = google_compute_region_url_map.this.id
}

resource "google_compute_forwarding_rule" "this" {
  for_each = local.listeners

  project               = var.project_id
  name                  = "${local.prefix}-${each.key}-fr"
  region                = var.region
  load_balancing_scheme = "INTERNAL_MANAGED"
  ip_protocol           = "TCP"
  port_range            = each.value
  network               = var.network
  subnetwork            = var.subnetwork
  ip_address            = google_compute_address.this.address
  target                = each.key == "https" ? google_compute_region_target_https_proxy.this[0].id : google_compute_region_target_http_proxy.this[0].id
  allow_global_access   = var.allow_global_access
  labels                = var.labels

  depends_on = [terraform_data.proxy_only_ready]
}
