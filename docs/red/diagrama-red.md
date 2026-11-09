# Diagrama de la red en Terraform

El Diagrama 2 del equipo con cada caja etiquetada por el módulo de Terraform que
la crea. GitHub y VS Code dibujan los bloques Mermaid directamente.

## Topología

```mermaid
flowchart TB
  internet((Internet))
  oficina["Oficinas y datacenter Banorte<br/>192.168.0.0/16<br/><i>o bnt-sim-onprem-vpc (simulación)</i>"]

  subgraph hub["bnt-common-net-hub-vpc · 10.0.0.0/16 · module.hub (network-hub)"]
    direction TB
    hubsn["Subredes 10.0.0.0/24 (us-central1)<br/>10.0.1.0/24 (us-east4)"]
    cr["Cloud Router ASN 64514<br/>google_compute_router.vpn"]
    vpn["HA VPN · 2 túneles · BGP<br/>module.vpn_hub (hybrid-connectivity)"]
    dnsfwd["DNS: zona de reenvío on-prem<br/>+ política inbound"]
    fwhub["Firewall deny-all<br/>module.firewall"]
  end

  subgraph dev["bnt-dev-net-spoke-vpc · 10.10.0.0/16 · network-spoke"]
    devsn["Subred 10.10.0.0/20<br/>pods 10.10.64.0/18 · svc 10.10.128.0/20"]
    devnat["Cloud Router + Cloud NAT"]
    devpsa["PSA 10.10.240.0/20"]
    devdns["DNS: dev.gcp.bnt.internal<br/>googleapis · peering on-prem"]
    devfw["Firewall deny-all"]
  end

  subgraph qa["bnt-qa-net-spoke-vpc · 10.20.0.0/16 · network-spoke"]
    qasn["Subred 10.20.0.0/20"]
    qanat["Cloud Router + Cloud NAT"]
    qafw["Firewall deny-all"]
  end

  subgraph prod["bnt-prod-net-spoke-vpc · 10.30.0.0/16 · network-spoke"]
    prodsn["us-central1 10.30.0.0/20"]
    prodsn4["us-east4 (DR) 10.30.16.0/20"]
    prodnat["Cloud NAT ×2 (una por región)"]
    prodpsa["PSA 10.30.240.0/20"]
    prodfw["Firewall deny-all"]
  end

  oficina <-->|"IPsec + BGP<br/>169.254.0.0/30 · 169.254.1.0/30"| vpn
  vpn --- cr
  hub <-->|"peering<br/>hub exporta rutas custom"| dev
  hub <-->|peering| qa
  hub <-->|peering| prod
  devnat -->|solo salida| internet
  qanat -->|solo salida| internet
  prodnat -->|solo salida| internet

  dev -.-|"sin ruta: peering no transitivo<br/>+ deny-other-envs"| qa
  qa -.-|sin ruta| prod
```

Cómo leerlo:

- **Flechas sólidas:** conectividad que el código crea.
- **Líneas punteadas "sin ruta":** comunicación que el diseño impide. dev, qa y prod no
  tienen ruta entre sí (el peering no es transitivo) y, además, cada firewall
  niega los /16 de los otros dos.
- **Cloud Armor y el balanceador global** (flujo 1) no aparecen: se conectan en
  el sprint 6, cuando haya backends.

## Flujo de DNS (flujo 4)

```mermaid
sequenceDiagram
  participant VM as VM en prod
  participant SP as Cloud DNS (VPC prod)
  participant HUB as Cloud DNS (VPC hub)
  participant OF as DNS oficina 192.168.0.53

  VM->>SP: app.banorte.onprem?
  Note over SP: zona de peering → hub<br/>(module.dns)
  SP->>HUB: resolver como el hub
  Note over HUB: zona de reenvío<br/>(module.hub)
  HUB->>OF: consulta desde 35.199.192.0/19 por la VPN
  OF-->>HUB: respuesta (regresa porque el hub anuncia 35.199.192.0/19)
  HUB-->>VM: 192.168.x.x

  OF->>HUB: api.prod.gcp.bnt.internal? (a la IP inbound del hub)
  Note over HUB: la zona de prod también es visible para el hub
  HUB-->>OF: 10.30.x.x
```

## Recurso por recurso

| Caja | Recursos de Terraform |
|---|---|
| VPC del hub | `module.hub.google_compute_network.this`, `google_compute_subnetwork.this["usc1"/"use4"]`, `google_compute_route.googleapis` |
| Cloud Router del hub | `module.hub.google_compute_router.vpn` |
| HA VPN | `module.vpn_hub.google_compute_ha_vpn_gateway.this`, `google_compute_vpn_tunnel.this["0"/"1"]`, `google_compute_router_interface.this`, `google_compute_router_peer.this` |
| DNS del hub | `module.hub.google_dns_managed_zone.onprem_forwarding`, `google_dns_policy.inbound` |
| VPC de cada spoke | `module.spoke.google_compute_network.this`, `google_compute_subnetwork.this`, `google_compute_subnetwork.proxy_only` |
| Peering | `module.spoke.google_compute_network_peering.spoke_to_hub` y `hub_to_spoke` |
| NAT de cada spoke | `module.spoke.google_compute_router.nat`, `google_compute_router_nat.this` |
| Datos con IP privada | `module.spoke.google_compute_global_address.psa`, `google_service_networking_connection.psa` |
| DNS de cada spoke | `module.dns.google_dns_managed_zone.private`, `googleapis`, `onprem_peering` y sus `google_dns_record_set` |
| Firewall | `module.firewall.google_compute_network_firewall_policy`, `..._association`, `..._rule` (o las variantes jerárquicas) |
| Oficina simulada | `google_compute_network.sim`, `google_compute_subnetwork.sim`, `google_compute_router.sim`, `google_compute_firewall.sim`, `module.vpn_sim` |
