# Salidas para 4-projects (Shared VPC) y 5-workloads (GKE, Cloud SQL, balanceadores).

output "project_id" {
  description = "ID del proyecto donde vive la VPC de prod."
  value       = local.project_id
}

output "network_id" {
  description = "ID de la VPC de prod."
  value       = module.spoke.network_id
}

output "network_self_link" {
  description = "Self-link de la VPC de prod."
  value       = module.spoke.network_self_link
}

output "network_name" {
  description = "Nombre de la VPC de prod."
  value       = module.spoke.network_name
}

output "subnets" {
  description = "Subredes de prod por alias, con los nombres de sus rangos secundarios para GKE."
  value       = module.spoke.subnets
}

output "proxy_only_subnets" {
  description = "Subredes proxy-only de prod por alias."
  value       = module.spoke.proxy_only_subnets
}

output "psa_range_name" {
  description = "Nombre del rango de Private Service Access de prod."
  value       = module.spoke.psa_range_name
}

output "psa_connection_peering" {
  description = "Peering de Private Service Access de prod; Cloud SQL y Memorystore dependen de él."
  value       = module.spoke.psa_connection_peering
}

output "nat_names" {
  description = "Cloud NAT de prod por región."
  value       = module.spoke.nat_names
}

output "peering_names" {
  description = "Nombres de los dos lados del peering con el hub."
  value       = module.spoke.peering_names
}

output "firewall_policy_name" {
  description = "Política de firewall de prod; los puertos de las apps se abren ahí con extra_ingress_rules."
  value       = module.firewall.policy_name
}

output "dns_zones" {
  description = "Nombres de las zonas DNS de prod."
  value = {
    private        = module.dns.private_zone_name
    private_domain = module.dns.private_zone_dns_name
    googleapis     = module.dns.googleapis_zone_name
    onprem_peering = module.dns.onprem_peering_zone_name
  }
}

output "shared_vpc_host_enabled" {
  description = "Indica si el proyecto de prod es host de Shared VPC."
  value       = module.spoke.shared_vpc_host_enabled
}
