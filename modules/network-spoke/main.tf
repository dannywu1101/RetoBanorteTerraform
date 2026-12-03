# Spoke de un entorno (dev, qa o prod) de la topología hub-and-spoke.
# Cada entorno tiene su propia VPC conectada al hub por peering. Como el peering
# no es transitivo, los entornos no se alcanzan entre sí (ADR 0001).

locals {
  name_prefix = "bnt-${var.env}-net-spoke"

  # Un Cloud Router + Cloud NAT por cada región donde el spoke tiene subredes.
  nat_regions = toset([for s in values(var.subnets) : s.region])
}

resource "google_compute_network" "this" {
  # Falso positivo: CKV2_GCP_18 solo reconoce reglas clásicas (google_compute_firewall).
  # Esta VPC se protege con una política de firewall de red (módulo firewall:
  # google_compute_network_firewall_policy + su asociación) que termina en deny-all.
  #checkov:skip=CKV2_GCP_18:La VPC usa una network firewall policy con deny-all (módulo firewall), no reglas clásicas
  project = var.project_id
  name    = "${local.name_prefix}-vpc"

  auto_create_subnetworks = false

  # GLOBAL para que las rutas a on-prem importadas del hub sirvan en ambas regiones.
  routing_mode = "GLOBAL"

  # Si algún rango se solapa (entre sí, con el hub, con on-prem o con otro
  # entorno) el plan falla aquí, antes de crear nada. El cálculo está en cidr.tf.
  lifecycle {
    precondition {
      condition     = length(local.cidr_conflicts) == 0
      error_message = "Hay rangos que se solapan: ${join("; ", local.cidr_conflicts)}."
    }
  }
}

resource "google_compute_subnetwork" "this" {
  for_each = var.subnets

  project       = var.project_id
  name          = "${local.name_prefix}-${each.key}-snet"
  region        = each.value.region
  network       = google_compute_network.this.id
  ip_cidr_range = each.value.cidr

  # Requisito de la especificación: APIs de Google sin IP pública.
  private_ip_google_access = true

  # Rangos alias reservados desde ahora para los pods y services de GKE (ADR 0003).
  dynamic "secondary_ip_range" {
    for_each = each.value.secondary_ranges
    content {
      range_name    = secondary_ip_range.key
      ip_cidr_range = secondary_ip_range.value
    }
  }

  # Flow logs de todos los flujos (muestreo 1.0) con todos los metadatos: lo pide
  # el control CIS 3.8. La especificación de Banorte pide 0.5 como mínimo;
  # flow_log_sampling permite bajarlo hasta ahí si el costo de logs lo exige.
  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = var.flow_log_sampling
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Subredes reservadas para los proxies Envoy de los balanceadores internos L7.
# Google las administra: no admiten VMs, flow logs ni Private Google Access.
resource "google_compute_subnetwork" "proxy_only" {
  for_each = var.proxy_only_subnets

  project       = var.project_id
  name          = "${local.name_prefix}-${each.key}-proxy-snet"
  region        = each.value.region
  network       = google_compute_network.this.id
  ip_cidr_range = each.value.cidr
  purpose       = "REGIONAL_MANAGED_PROXY"
  role          = "ACTIVE"
}

# --- Logs de consultas DNS (control CIS 2.12) ---

# Cloud DNS solo registra las consultas de una VPC si la VPC tiene una política
# con enable_logging. La del hub ya la tiene (módulo network-hub); esta cubre al
# spoke. No abre reenvío entrante: la oficina pregunta al hub, no a los spokes.
# Una VPC admite una sola política de DNS.
resource "google_dns_policy" "logging" {
  count = var.enable_dns_logging ? 1 : 0

  project                   = var.project_id
  name                      = "${local.name_prefix}-dns-logging-policy"
  description               = "Registra las consultas DNS del spoke ${var.env}"
  enable_inbound_forwarding = false
  enable_logging            = true

  networks {
    network_url = google_compute_network.this.id
  }
}

# --- Salida a internet: Cloud NAT por spoke (ADR 0002) ---

# Este router solo sostiene al NAT; no habla BGP con nadie.
resource "google_compute_router" "nat" {
  for_each = local.nat_regions

  project = var.project_id
  name    = "${local.name_prefix}-${each.key}-nat-cr"
  region  = each.key
  network = google_compute_network.this.id
}

resource "google_compute_router_nat" "this" {
  for_each = local.nat_regions

  project = var.project_id
  name    = "${local.name_prefix}-${each.key}-nat"
  region  = each.key
  router  = google_compute_router.nat[each.key].name

  # IPs de salida administradas por Google; las VMs siguen sin IP pública.
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# --- Private Service Access: IP privada para Cloud SQL, Memorystore y Filestore ---

resource "google_compute_global_address" "psa" {
  count = var.psa_cidr != null ? 1 : 0

  project       = var.project_id
  name          = "${local.name_prefix}-psa-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = split("/", var.psa_cidr)[0]
  prefix_length = tonumber(split("/", var.psa_cidr)[1])
  network       = google_compute_network.this.id
  labels        = var.labels
}

# Peering con la red de servicios de Google: ahí vivirán las instancias administradas.
resource "google_service_networking_connection" "psa" {
  count = var.psa_cidr != null ? 1 : 0

  network                 = google_compute_network.this.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = concat([google_compute_global_address.psa[0].name], var.additional_psa_range_names)
}

# --- Peering con el hub (se crea en los dos sentidos; si falta uno queda INACTIVE) ---

resource "google_compute_network_peering" "spoke_to_hub" {
  name         = "${local.name_prefix}-to-hub-peer"
  network      = google_compute_network.this.self_link
  peer_network = var.hub_network_self_link

  # El spoke importa las rutas dinámicas del hub: así aprende cómo llegar a on-prem.
  import_custom_routes = true
  export_custom_routes = false
}

resource "google_compute_network_peering" "hub_to_spoke" {
  name         = "${trimsuffix(var.hub_network_name, "-vpc")}-to-${var.env}-peer"
  network      = var.hub_network_self_link
  peer_network = google_compute_network.this.self_link

  # El hub exporta las rutas que su Cloud Router aprende por BGP de la oficina.
  export_custom_routes = true
  import_custom_routes = false

  # GCP no permite crear dos peerings a la vez sobre la misma red.
  depends_on = [google_compute_network_peering.spoke_to_hub]
}

# --- Shared VPC (solo modo landing zone) ---

# Convierte este proyecto en host para que los proyectos de aplicación
# (etapa 4-projects) usen estas subredes sin administrar la red.
resource "google_compute_shared_vpc_host_project" "this" {
  count = var.enable_shared_vpc_host ? 1 : 0

  project = var.project_id

  depends_on = [google_compute_network.this]
}
