# Pruebas del módulo hybrid-connectivity. Usan un proveedor simulado: no tocan
# GCP ni necesitan credenciales.

mock_provider "google" {}

variables {
  project_id        = "bnt-sandbox-test"
  name_prefix       = "bnt-common-net-hub"
  region            = "us-central1"
  network_self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-common-net-hub-vpc"
  router_name       = "bnt-common-net-hub-vpn-cr"
  peer              = { gcp_gateway = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/regions/us-central1/vpnGateways/bnt-sim-onprem-havpn-gw" }
  peer_asn          = 65001
  shared_secret     = "secreto-de-prueba-no-real-123456"
  advertised_ip_ranges = [
    "10.10.0.0/16", "10.20.0.0/16", "10.30.0.0/16", "35.199.192.0/19",
  ]
  labels = {
    env         = "common"
    app         = "network"
    owner       = "gcp-red-admins"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "dos_tuneles_uno_por_interfaz" {
  command = plan

  assert {
    condition     = length(google_compute_vpn_tunnel.this) == 2
    error_message = "HA VPN requiere 2 túneles."
  }

  assert {
    condition     = toset([for t in google_compute_vpn_tunnel.this : t.vpn_gateway_interface]) == toset([0, 1])
    error_message = "Los túneles deben usar las interfaces 0 y 1."
  }

  assert {
    condition     = alltrue([for t in google_compute_vpn_tunnel.this : t.ike_version == 2])
    error_message = "Los túneles deben usar IKEv2."
  }
}

run "interfaces_y_peers_bgp" {
  command = plan

  assert {
    condition     = google_compute_router_interface.this["0"].ip_range == "169.254.0.1/30" && google_compute_router_interface.this["1"].ip_range == "169.254.1.1/30"
    error_message = "Las interfaces deben tomar la IP .1 de cada /30."
  }

  assert {
    condition     = google_compute_router_peer.this["0"].peer_ip_address == "169.254.0.2" && google_compute_router_peer.this["1"].peer_ip_address == "169.254.1.2"
    error_message = "El peer BGP debe ser la IP .2 de cada /30."
  }

  assert {
    condition     = alltrue([for p in google_compute_router_peer.this : p.peer_asn == 65001])
    error_message = "El ASN del peer debe ser 65001."
  }
}

run "lado_opuesto_invierte_las_ips" {
  command = plan

  variables {
    bgp_host_index = 2
  }

  assert {
    condition     = google_compute_router_interface.this["0"].ip_range == "169.254.0.2/30"
    error_message = "Con bgp_host_index = 2 la IP local es la .2."
  }

  assert {
    condition     = google_compute_router_peer.this["0"].peer_ip_address == "169.254.0.1"
    error_message = "Con bgp_host_index = 2 el peer es la .1."
  }
}

run "anuncios_custom_con_spokes_y_cloud_dns" {
  command = plan

  assert {
    condition     = alltrue([for p in google_compute_router_peer.this : p.advertise_mode == "CUSTOM"])
    error_message = "El hub debe anunciar en modo CUSTOM."
  }

  assert {
    condition     = alltrue([for p in google_compute_router_peer.this : contains(p.advertised_groups, "ALL_SUBNETS")])
    error_message = "En CUSTOM hay que anunciar también las subredes propias."
  }

  assert {
    condition = alltrue([
      for p in google_compute_router_peer.this :
      toset([for r in p.advertised_ip_ranges : r.range]) == toset(["10.10.0.0/16", "10.20.0.0/16", "10.30.0.0/16", "35.199.192.0/19"])
    ])
    error_message = "Deben anunciarse los /16 de los spokes y 35.199.192.0/19."
  }
}

run "modo_default_no_anuncia_rangos_extra" {
  command = plan

  variables {
    advertise_mode = "DEFAULT"
  }

  assert {
    condition     = alltrue([for p in google_compute_router_peer.this : length(p.advertised_ip_ranges) == 0])
    error_message = "En DEFAULT no se anuncian rangos extra."
  }
}

run "peer_gcp_no_crea_gateway_externo" {
  command = plan

  assert {
    condition     = length(google_compute_external_vpn_gateway.peer) == 0
    error_message = "Con peer de GCP no debe crearse gateway externo."
  }

  assert {
    condition     = google_compute_vpn_tunnel.this["0"].peer_gcp_gateway == var.peer.gcp_gateway
    error_message = "El túnel debe apuntar al gateway de GCP del otro extremo."
  }
}

run "peer_externo_con_dos_ips" {
  command = plan

  variables {
    peer = { external_ips = ["203.0.113.10", "203.0.113.11"] }
  }

  assert {
    condition     = google_compute_external_vpn_gateway.peer[0].redundancy_type == "TWO_IPS_REDUNDANCY"
    error_message = "Con 2 IPs la redundancia es TWO_IPS_REDUNDANCY."
  }

  assert {
    condition     = toset([for t in google_compute_vpn_tunnel.this : t.peer_external_gateway_interface]) == toset([0, 1])
    error_message = "Cada túnel debe ir a una interfaz distinta del equipo de la oficina."
  }
}

run "peer_externo_con_una_ip" {
  command = plan

  variables {
    peer = { external_ips = ["203.0.113.10"] }
  }

  assert {
    condition     = google_compute_external_vpn_gateway.peer[0].redundancy_type == "SINGLE_IP_INTERNALLY_REDUNDANT"
    error_message = "Con 1 IP la redundancia es SINGLE_IP_INTERNALLY_REDUNDANT."
  }

  assert {
    condition     = alltrue([for t in google_compute_vpn_tunnel.this : t.peer_external_gateway_interface == 0])
    error_message = "Con una sola IP ambos túneles van a la interfaz 0."
  }
}

run "falla_con_un_solo_tunel" {
  command = plan

  variables {
    tunnel_ranges = ["169.254.0.0/30"]
  }

  expect_failures = [var.tunnel_ranges]
}

run "falla_con_rango_no_link_local" {
  command = plan

  variables {
    tunnel_ranges = ["10.0.0.0/30", "169.254.1.0/30"]
  }

  expect_failures = [var.tunnel_ranges]
}

run "falla_con_asn_publico" {
  command = plan

  variables {
    peer_asn = 15169
  }

  expect_failures = [var.peer_asn]
}

run "falla_con_los_dos_tipos_de_peer" {
  command = plan

  variables {
    peer = {
      gcp_gateway  = "https://www.googleapis.com/compute/v1/projects/x/regions/us-central1/vpnGateways/y"
      external_ips = ["203.0.113.10"]
    }
  }

  expect_failures = [var.peer]
}
