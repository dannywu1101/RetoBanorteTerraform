output "gateway_self_link" {
  description = "Self-link del HA VPN gateway; el otro extremo lo usa como peer (simulación)."
  value       = google_compute_ha_vpn_gateway.this.self_link
}

output "gateway_ips" {
  description = "IPs públicas del HA VPN gateway (interfaz 0 y 1): se las das al equipo de la oficina."
  value       = [for i in google_compute_ha_vpn_gateway.this.vpn_interfaces : i.ip_address]
}

output "tunnel_names" {
  description = "Nombres de los dos túneles."
  value       = [for t in google_compute_vpn_tunnel.this : t.name]
}

output "bgp_sessions" {
  description = "Sesiones BGP por túnel: IP local, IP del peer y ASN del peer."
  value = {
    for k, p in google_compute_router_peer.this : k => {
      local_ip = p.ip_address
      peer_ip  = p.peer_ip_address
      peer_asn = p.peer_asn
    }
  }
}
