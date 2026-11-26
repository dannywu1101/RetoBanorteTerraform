# 3-networks / shared: el hub de la red (Diagrama 2).
# Se aplica antes que dev, qa y prod: los spokes leen sus salidas con
# terraform_remote_state para hacer el peering.

locals {
  labels = {
    env         = "common"
    app         = var.app
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "terraform"
  }
}

module "hub" {
  source = "../../../../modules/network-hub"

  project_id = var.hub_project_id
  subnets    = var.hub_subnets

  onprem_cidrs       = var.onprem_cidrs
  onprem_dns_domain  = local.effective_dns_domain
  onprem_dns_servers = local.effective_dns_servers

  router_asn     = var.router_asn
  googleapis_vip = var.googleapis_vip

  labels = local.labels
}

# El hub no aloja cargas, pero igual queda en deny-all: solo IAP, health checks
# y su tráfico interno. El tráfico oficina -> spoke solo transita por el hub y lo
# filtra el firewall del spoke destino, no este.
module "firewall" {
  source = "../../../../modules/firewall"

  project_id = var.hub_project_id
  env        = "common"
  network_id = module.hub.network_id

  internal_cidrs       = [var.hub_cidr]
  onprem_cidrs         = var.onprem_cidrs
  onprem_allowed_ports = var.onprem_allowed_ports

  use_hierarchical_policy = var.use_hierarchical_firewall
  folder_id               = var.folder_id
}
