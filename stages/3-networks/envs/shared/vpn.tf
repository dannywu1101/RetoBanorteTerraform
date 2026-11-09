# HA VPN del hub hacia la oficina (flujo 3 del Diagrama 2).
# El peer es la oficina real o la VPC simulada de onprem-sim.tf.

locals {
  vpn_mode = var.enable_onprem_simulation ? "simulation" : (length(var.onprem_vpn_peer_ips) > 0 ? "external" : "none")

  # El hub anuncia a on-prem, además de sus subredes:
  #   - los /16 de cada entorno: el router no ve las subredes de los spokes
  #     (están detrás del peering) y la oficina necesita la ruta de regreso;
  #   - 35.199.192.0/19: origen de las consultas de Cloud DNS a la oficina.
  cloud_dns_forwarding_range = "35.199.192.0/19"
  vpn_advertised_ranges      = concat(values(var.environment_cidrs), [local.cloud_dns_forwarding_range])

  # one(...) devuelve null cuando el recurso no existe en el modo actual.
  vpn_shared_secret = (
    local.vpn_mode == "simulation" ? one(random_password.vpn_sim[*].result) :
    local.vpn_mode == "external" ? one(data.google_secret_manager_secret_version.vpn[*].secret_data) :
    null
  )
}

# VPN real: la clave IKE vive en Secret Manager (la creará 2-security).
data "google_secret_manager_secret_version" "vpn" {
  count = local.vpn_mode == "external" ? 1 : 0

  project = var.hub_project_id
  secret  = var.vpn_shared_secret_id
}

# Simulación: no hay nadie con quien acordar una clave, así que se genera aquí.
# Es el único caso en que se permite crear el secreto con Terraform.
resource "random_password" "vpn_sim" {
  count = local.vpn_mode == "simulation" ? 1 : 0

  length  = 32
  special = false # algunos equipos VPN rechazan símbolos en la PSK
}

module "vpn_hub" {
  source = "../../../../modules/hybrid-connectivity"
  count  = local.vpn_mode == "none" ? 0 : 1

  project_id        = var.hub_project_id
  name_prefix       = "bnt-common-net-hub"
  region            = module.hub.router_region
  network_self_link = module.hub.network_self_link
  router_name       = module.hub.router_name

  # Se indexa [0] (no [*]) para que Terraform solo dependa del gateway del otro
  # lado y no de todo el módulo; con [*] las dos instancias formarían un ciclo.
  peer = local.vpn_mode == "simulation" ? {
    gcp_gateway  = module.vpn_sim[0].gateway_self_link
    external_ips = []
    } : {
    gcp_gateway  = null
    external_ips = var.onprem_vpn_peer_ips
  }

  peer_asn       = var.onprem_asn
  tunnel_ranges  = var.vpn_tunnel_ranges
  bgp_host_index = 1
  shared_secret  = local.vpn_shared_secret

  advertise_mode       = "CUSTOM"
  advertised_ip_ranges = local.vpn_advertised_ranges

  labels = local.labels
}
