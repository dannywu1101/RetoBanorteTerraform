# DNS de un entorno (flujo 4 del Diagrama 2):
#   1. zona privada propia (<env>.gcp.bnt.internal.)
#   2. zona googleapis.com. que manda las APIs de Google a la VIP privada
#   3. zona de peering hacia el hub para el dominio on-prem

locals {
  name_prefix = "bnt-${var.env}-net"

  private_zone_domain = coalesce(var.private_zone_domain, "${var.env}.gcp.bnt.internal.")

  # Las cuatro IPs de cada VIP (un /30), publicadas por Google.
  googleapis_vips = {
    restricted = {
      host = "restricted.googleapis.com."
      ips  = ["199.36.153.4", "199.36.153.5", "199.36.153.6", "199.36.153.7"]
    }
    private = {
      host = "private.googleapis.com."
      ips  = ["199.36.153.8", "199.36.153.9", "199.36.153.10", "199.36.153.11"]
    }
  }
  vip = local.googleapis_vips[var.googleapis_vip]

  # La zona del entorno también es visible para el hub: la política de reenvío
  # entrante del hub solo responde a la oficina por las zonas que el hub puede ver.
  private_zone_networks = var.hub_network_id == null ? [var.network_id] : [var.network_id, var.hub_network_id]
}

# 1. Zona privada del entorno. Aquí registrarán sus nombres las cargas de los sprints 6 y 7.
resource "google_dns_managed_zone" "private" {
  project     = var.project_id
  name        = "${local.name_prefix}-private-zone"
  dns_name    = local.private_zone_domain
  description = "Zona privada del entorno ${var.env}"
  visibility  = "private"
  labels      = var.labels

  private_visibility_config {
    dynamic "networks" {
      for_each = local.private_zone_networks
      content {
        network_url = networks.value
      }
    }
  }
}

# 2. Zona que "tapa" googleapis.com dentro de la VPC: las llamadas a las APIs de
# Google se resuelven a la VIP privada y nunca salen por internet.
resource "google_dns_managed_zone" "googleapis" {
  project     = var.project_id
  name        = "${local.name_prefix}-googleapis-zone"
  dns_name    = "googleapis.com."
  description = "APIs de Google por la VIP ${var.googleapis_vip}"
  visibility  = "private"
  labels      = var.labels

  private_visibility_config {
    networks {
      network_url = var.network_id
    }
  }
}

resource "google_dns_record_set" "googleapis_vip" {
  project      = var.project_id
  managed_zone = google_dns_managed_zone.googleapis.name
  name         = local.vip.host
  type         = "A"
  ttl          = 300
  rrdatas      = local.vip.ips
}

# Cualquier *.googleapis.com (storage, sqladmin, etc.) apunta a la VIP.
resource "google_dns_record_set" "googleapis_wildcard" {
  project      = var.project_id
  managed_zone = google_dns_managed_zone.googleapis.name
  name         = "*.googleapis.com."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = [local.vip.host]
}

# 3. Peering DNS: las consultas del dominio on-prem se resuelven "como si" se
# hicieran desde el hub, que es quien tiene la zona de reenvío a la oficina.
# Así el reenvío se configura una sola vez, en el hub.
resource "google_dns_managed_zone" "onprem_peering" {
  count = var.onprem_dns_domain != null ? 1 : 0

  project     = var.project_id
  name        = "${local.name_prefix}-onprem-peering-zone"
  dns_name    = var.onprem_dns_domain
  description = "Peering DNS hacia el hub para el dominio on-prem"
  visibility  = "private"
  labels      = var.labels

  private_visibility_config {
    networks {
      network_url = var.network_id
    }
  }

  peering_config {
    target_network {
      network_url = var.hub_network_id
    }
  }
}
