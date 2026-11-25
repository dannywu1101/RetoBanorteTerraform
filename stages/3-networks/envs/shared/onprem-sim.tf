# Simulación de la oficina de Banorte (solo con enable_onprem_simulation = true).
# Sirve para probar el criterio de aceptación "una VM en prod alcanza un host
# on-prem por IP privada y resuelve su DNS" sin tener la oficina real.
# Todo vive en el proyecto del hub para no requerir un proyecto extra.

locals {
  sim_enabled = local.vpn_mode == "simulation"
  sim_prefix  = "bnt-sim-onprem"
  sim_region  = module.hub.router_region

  # Lo que la "oficina" acepta desde GCP. Es un firewall de prueba, no el de Banorte.
  sim_firewall_rules = {
    allow-from-gcp = {
      description = "Pruebas de conectividad desde hub y spokes"
      ranges      = concat([var.hub_cidr], values(var.environment_cidrs))
      allow = [
        { protocol = "icmp", ports = [] },
        { protocol = "tcp", ports = ["22", "80", "443"] },
      ]
    }
    allow-dns-from-cloud-dns = {
      description = "Consultas que Cloud DNS reenvía al DNS simulado"
      ranges      = [local.cloud_dns_forwarding_range]
      allow = [
        { protocol = "udp", ports = ["53"] },
        { protocol = "tcp", ports = ["53"] },
      ]
    }
    allow-iap-ssh = {
      description = "Administración de las VMs de prueba por IAP"
      ranges      = ["35.235.240.0/20"]
      allow       = [{ protocol = "tcp", ports = ["22"] }]
    }
  }
}

resource "google_compute_network" "sim" {
  count = local.sim_enabled ? 1 : 0

  project                 = var.hub_project_id
  name                    = "${local.sim_prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "GLOBAL"
}

resource "google_compute_subnetwork" "sim" {
  count = local.sim_enabled ? 1 : 0

  project                  = var.hub_project_id
  name                     = "${local.sim_prefix}-usc1-snet"
  region                   = local.sim_region
  network                  = google_compute_network.sim[0].id
  ip_cidr_range            = var.sim_subnet_cidr
  private_ip_google_access = true

  # Muestreo completo, igual que el hub y los spokes (control CIS 3.8).
  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 1.0
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Logs de consultas DNS de la VPC simulada (control CIS 2.12). Cloud DNS solo
# registra las consultas de una VPC con una política que tenga enable_logging;
# las del hub y los spokes ya la tienen. Sin reenvío entrante: nadie le pregunta
# a esta VPC. Mismo count que la red: sin simulación no se crea nada.
resource "google_dns_policy" "sim" {
  count = local.sim_enabled ? 1 : 0

  project                   = var.hub_project_id
  name                      = "${local.sim_prefix}-dns-logging-policy"
  description               = "Registra las consultas DNS de la VPC simulada de la oficina"
  enable_inbound_forwarding = false
  enable_logging            = true

  networks {
    network_url = google_compute_network.sim[0].id
  }
}

# Hace el papel del router de la oficina: habla BGP con el hub con el ASN on-prem.
resource "google_compute_router" "sim" {
  count = local.sim_enabled ? 1 : 0

  project = var.hub_project_id
  name    = "${local.sim_prefix}-vpn-cr"
  region  = local.sim_region
  network = google_compute_network.sim[0].id

  bgp {
    asn = var.onprem_asn
  }
}

resource "google_compute_firewall" "sim" {
  for_each = local.sim_enabled ? local.sim_firewall_rules : {}

  project       = var.hub_project_id
  name          = "${local.sim_prefix}-${each.key}-fw"
  description   = each.value.description
  network       = google_compute_network.sim[0].id
  direction     = "INGRESS"
  source_ranges = each.value.ranges

  dynamic "allow" {
    for_each = each.value.allow
    content {
      protocol = allow.value.protocol
      ports    = length(allow.value.ports) > 0 ? allow.value.ports : null
    }
  }

  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}

# Lado "oficina" de la VPN: el mismo módulo, con el hub como peer.
# bgp_host_index = 2 toma la otra IP de cada /30; DEFAULT anuncia solo 192.168.x.
module "vpn_sim" {
  source = "../../../../modules/hybrid-connectivity"
  count  = local.sim_enabled ? 1 : 0

  project_id        = var.hub_project_id
  name_prefix       = local.sim_prefix
  region            = local.sim_region
  network_self_link = google_compute_network.sim[0].self_link
  router_name       = google_compute_router.sim[0].name

  peer = {
    gcp_gateway  = module.vpn_hub[0].gateway_self_link
    external_ips = []
  }

  peer_asn       = var.router_asn
  tunnel_ranges  = var.vpn_tunnel_ranges
  bgp_host_index = 2
  shared_secret  = local.vpn_shared_secret
  advertise_mode = "DEFAULT"

  labels = merge(local.labels, { env = "sim" })
}
