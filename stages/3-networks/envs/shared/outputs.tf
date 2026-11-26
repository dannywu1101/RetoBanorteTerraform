# Estas salidas son el contrato con los spokes (envs/dev, qa, prod) y con las
# etapas 4-projects y 5-workloads.

output "mode" {
  description = "Modo de despliegue (sandbox o landing_zone); los spokes lo heredan."
  value       = var.mode
}

output "hub_project_id" {
  description = "ID del proyecto del hub."
  value       = var.hub_project_id
}

output "hub_network_id" {
  description = "ID de la VPC del hub."
  value       = module.hub.network_id
}

output "hub_network_self_link" {
  description = "Self-link de la VPC del hub."
  value       = module.hub.network_self_link
}

output "hub_network_name" {
  description = "Nombre de la VPC del hub."
  value       = module.hub.network_name
}

output "hub_subnets" {
  description = "Subredes del hub por alias."
  value       = module.hub.subnets
}

output "hub_router" {
  description = "Cloud Router del hub donde se conectará la HA VPN."
  value = {
    name   = module.hub.router_name
    region = module.hub.router_region
  }
}

output "hub_cidr" {
  description = "Bloque reservado para el hub."
  value       = var.hub_cidr
}

output "environment_cidrs" {
  description = "Bloque /16 de cada entorno."
  value       = var.environment_cidrs
}

output "onprem_cidrs" {
  description = "Bloques de las oficinas y el datacenter on-prem."
  value       = var.onprem_cidrs
}

output "onprem_dns_domain" {
  description = "Dominio DNS que el hub reenvía a on-prem (el real, o el de la oficina simulada si está encendida), o null si no hay."
  value       = local.effective_dns_domain
}

output "onprem_forwarding_zone_name" {
  description = "Zona de reenvío al DNS on-prem, o null si aún no existe."
  value       = module.hub.onprem_forwarding_zone_name
}

output "firewall_policy_name" {
  description = "Política de firewall del hub."
  value       = module.firewall.policy_name
}

output "googleapis_vip" {
  description = "VIP privada elegida para las APIs de Google."
  value       = var.googleapis_vip
}

output "vpn" {
  description = "Estado de la HA VPN: modo (none, simulation o external), IPs públicas del gateway del hub (se entregan a Banorte), túneles y sesiones BGP."
  value = {
    mode         = local.vpn_mode
    gateway_ips  = one(module.vpn_hub[*].gateway_ips)
    tunnels      = one(module.vpn_hub[*].tunnel_names)
    bgp_sessions = one(module.vpn_hub[*].bgp_sessions)
  }
}

output "onprem_sim" {
  description = "VPC simulada de la oficina, o null si la simulación está apagada."
  value = local.sim_enabled ? {
    network_self_link = google_compute_network.sim[0].self_link
    subnet_self_link  = google_compute_subnetwork.sim[0].self_link
    subnet_cidr       = google_compute_subnetwork.sim[0].ip_cidr_range
    dns_ip            = local.sim_dns_ip
    host_ip           = local.sim_host_ip
    dns_domain        = var.sim_dns_domain
  } : null
}
