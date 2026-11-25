# Hub de la topología hub-and-spoke (Diagrama 2).
# Aquí termina la HA VPN hacia las oficinas y vive el DNS híbrido.
# No hay cargas de trabajo ni Cloud NAT: el NAT va en cada spoke (ADR 0002).

locals {
  googleapis_vip_ranges = {
    restricted = "199.36.153.4/30" # restricted.googleapis.com, compatible con VPC-SC
    private    = "199.36.153.8/30" # private.googleapis.com
  }
}

resource "google_compute_network" "this" {
  # Falso positivo: CKV2_GCP_18 solo reconoce reglas clásicas (google_compute_firewall).
  # Esta VPC se protege con una política de firewall de red (módulo firewall:
  # google_compute_network_firewall_policy + su asociación) que termina en deny-all.
  #checkov:skip=CKV2_GCP_18:La VPC usa una network firewall policy con deny-all (módulo firewall), no reglas clásicas
  project = var.project_id
  name    = "${var.name_prefix}-vpc"

  # Subredes solo las que declaramos: nada de rangos automáticos en regiones no permitidas.
  auto_create_subnetworks = false

  # GLOBAL para que las rutas aprendidas por BGP en us-central1 sirvan también a us-east4 (DR).
  routing_mode = "GLOBAL"

  # El hub no necesita salir a internet; se quita la ruta 0.0.0.0/0 por defecto.
  delete_default_routes_on_create = true

  # Si algún rango se solapa (entre sí o con on-prem) el plan falla aquí,
  # antes de crear nada. El cálculo está en cidr.tf.
  lifecycle {
    precondition {
      condition     = length(local.cidr_conflicts) == 0
      error_message = "Hay rangos que se solapan: ${join("; ", local.cidr_conflicts)}."
    }
  }
}

# Única salida del hub: la VIP privada de las APIs de Google. Aunque el siguiente
# salto se llame "default-internet-gateway", este rango nunca sale de la red de Google.
resource "google_compute_route" "googleapis" {
  project          = var.project_id
  name             = "${var.name_prefix}-googleapis-rt"
  network          = google_compute_network.this.id
  dest_range       = local.googleapis_vip_ranges[var.googleapis_vip]
  next_hop_gateway = "default-internet-gateway"
  priority         = 1000
}

resource "google_compute_subnetwork" "this" {
  for_each = var.subnets

  project       = var.project_id
  name          = "${var.name_prefix}-${each.key}-snet"
  region        = each.value.region
  network       = google_compute_network.this.id
  ip_cidr_range = each.value.cidr

  # Requisito de la especificación: APIs de Google sin IP pública.
  private_ip_google_access = true

  # Flow logs de todos los flujos (muestreo 1.0) con todos los metadatos: lo pide
  # el control CIS 3.8. La especificación de Banorte pide 0.5 como mínimo;
  # flow_log_sampling permite bajarlo hasta ahí si el costo de logs lo exige.
  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = var.flow_log_sampling
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Cloud Router donde el módulo hybrid-connectivity colgará las interfaces y
# los peers BGP de la HA VPN. Se crea aquí para que el hub exista sin la VPN.
resource "google_compute_router" "vpn" {
  project = var.project_id
  name    = "${var.name_prefix}-vpn-cr"
  region  = var.router_region
  network = google_compute_network.this.id

  bgp {
    asn = var.router_asn
  }
}

# Reenvío condicional: las consultas del dominio on-prem se mandan al DNS de la oficina.
# Solo se crea cuando Banorte confirme el dominio y sus servidores.
resource "google_dns_managed_zone" "onprem_forwarding" {
  count = var.onprem_dns_domain != null ? 1 : 0

  project     = var.project_id
  name        = "${var.name_prefix}-onprem-fwd-zone"
  dns_name    = var.onprem_dns_domain
  description = "Reenvío del dominio on-prem al DNS de la oficina"
  visibility  = "private"
  labels      = var.labels

  private_visibility_config {
    networks {
      network_url = google_compute_network.this.id
    }
  }

  forwarding_config {
    dynamic "target_name_servers" {
      for_each = toset(var.onprem_dns_servers)
      content {
        ipv4_address = target_name_servers.value
        # "private": la consulta viaja por la VPN, no por internet.
        forwarding_path = "private"
      }
    }
  }
}

# Reenvío entrante: crea una IP en cada subred del hub para que el DNS de la
# oficina pueda preguntar por nombres de GCP.
resource "google_dns_policy" "inbound" {
  project                   = var.project_id
  name                      = "${var.name_prefix}-dns-inbound-policy"
  description               = "Permite a la oficina resolver nombres de GCP"
  enable_inbound_forwarding = true
  enable_logging            = true

  networks {
    network_url = google_compute_network.this.id
  }
}
