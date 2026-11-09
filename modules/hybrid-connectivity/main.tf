# Un extremo de una HA VPN con BGP (flujo 3 del Diagrama 2: oficina <-> hub).
# El módulo solo construye "este lado": para la simulación on-prem se instancia
# dos veces, una en el hub y otra en la VPC simulada, apuntando una a la otra.

locals {
  is_external = length(var.peer.external_ips) > 0

  # Una entrada por túnel: interfaz 0 y 1 del HA VPN gateway.
  tunnels = {
    for i, r in var.tunnel_ranges : tostring(i) => {
      interface = i
      local_ip  = cidrhost(r, var.bgp_host_index)
      peer_ip   = cidrhost(r, 3 - var.bgp_host_index) # la otra IP del /30
    }
  }
}

# Gateway con dos interfaces y dos IPs públicas administradas por Google.
resource "google_compute_ha_vpn_gateway" "this" {
  project = var.project_id
  name    = "${var.name_prefix}-havpn-gw"
  region  = var.region
  network = var.network_self_link
  labels  = var.labels
}

# Representa el equipo de la oficina. Solo con VPN real: con un peer de GCP no hace falta.
resource "google_compute_external_vpn_gateway" "peer" {
  count = local.is_external ? 1 : 0

  project         = var.project_id
  name            = "${var.name_prefix}-peer-gw"
  description     = "Equipo VPN de la oficina de Banorte"
  redundancy_type = length(var.peer.external_ips) == 2 ? "TWO_IPS_REDUNDANCY" : "SINGLE_IP_INTERNALLY_REDUNDANT"
  labels          = var.labels

  dynamic "interface" {
    for_each = var.peer.external_ips
    content {
      id         = interface.key
      ip_address = interface.value
    }
  }
}

resource "google_compute_vpn_tunnel" "this" {
  for_each = local.tunnels

  project               = var.project_id
  name                  = "${var.name_prefix}-tunnel-${each.key}"
  region                = var.region
  vpn_gateway           = google_compute_ha_vpn_gateway.this.id
  vpn_gateway_interface = each.value.interface
  router                = var.router_name
  ike_version           = 2
  labels                = var.labels

  # El secreto queda en el estado de Terraform (cifrado en el bucket remoto).
  # El proveedor google 6.x no ofrece una variante write-only; ver AVANCE.md.
  shared_secret = var.shared_secret

  # Con peer de GCP la interfaz remota es la misma que la local (0 con 0, 1 con 1).
  peer_gcp_gateway = local.is_external ? null : var.peer.gcp_gateway

  # Con una sola IP en la oficina, ambos túneles llegan a la interfaz 0.
  peer_external_gateway           = local.is_external ? google_compute_external_vpn_gateway.peer[0].id : null
  peer_external_gateway_interface = local.is_external ? min(each.value.interface, length(var.peer.external_ips) - 1) : null
}

# Interfaz del Cloud Router dentro de cada túnel: la IP link-local de este lado.
resource "google_compute_router_interface" "this" {
  for_each = local.tunnels

  project    = var.project_id
  name       = "${var.name_prefix}-if-${each.key}"
  region     = var.region
  router     = var.router_name
  ip_range   = "${each.value.local_ip}/30"
  vpn_tunnel = google_compute_vpn_tunnel.this[each.key].name
}

# Sesión BGP por túnel. Por aquí el hub aprende 192.168.0.0/16 y anuncia GCP.
resource "google_compute_router_peer" "this" {
  for_each = local.tunnels

  project         = var.project_id
  name            = "${var.name_prefix}-bgp-${each.key}"
  region          = var.region
  router          = var.router_name
  interface       = google_compute_router_interface.this[each.key].name
  ip_address      = each.value.local_ip
  peer_ip_address = each.value.peer_ip
  peer_asn        = var.peer_asn

  # En CUSTOM hay que pedir explícitamente las subredes propias (ALL_SUBNETS)
  # y sumar los rangos que el router no vería solo: los spokes (por peering)
  # y el rango de Cloud DNS, para que vuelvan las respuestas del reenvío.
  advertise_mode    = var.advertise_mode
  advertised_groups = var.advertise_mode == "CUSTOM" ? ["ALL_SUBNETS"] : null

  dynamic "advertised_ip_ranges" {
    for_each = var.advertise_mode == "CUSTOM" ? toset(var.advertised_ip_ranges) : toset([])
    content {
      range = advertised_ip_ranges.value
    }
  }
}
