# hybrid-connectivity

Un extremo de una HA VPN con BGP (flujo 3 del Diagrama 2: oficina ↔ hub).

Crea el HA VPN gateway, dos túneles (uno por interfaz, requisito del SLA de
99.99 %), y una interfaz y una sesión BGP por túnel en un Cloud Router que ya
existe. Con VPN real crea además el gateway externo que representa el equipo de
la oficina.

El módulo construye solo "este lado". Para la simulación on-prem se instancia
dos veces (hub y VPC simulada), cada una con la otra como `peer.gcp_gateway`, y
con `bgp_host_index` 1 y 2 para que las IPs link-local no choquen.

## Anuncios BGP

En el hub se usa `advertise_mode = "CUSTOM"` con `ALL_SUBNETS` más:

- los /16 de dev, qa y prod: el Cloud Router no ve las subredes de los spokes
  (están del otro lado del peering) y la oficina necesita la ruta de regreso;
- `35.199.192.0/19`: el origen de las consultas de Cloud DNS hacia el DNS de
  la oficina. Sin esta ruta las respuestas nunca regresan.

## Secreto compartido

`shared_secret` es `sensitive`, pero termina en el estado de Terraform: el
proveedor google 6.x no tiene una variante write-only para túneles. El estado
debe vivir en el bucket remoto cifrado de 0-bootstrap.

## Uso

Ver [`examples/basic`](examples/basic/main.tf).

## Pruebas

```bash
terraform init -backend=false
terraform test
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_google"></a> [google](#requirement\_google) | ~> 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_google"></a> [google](#provider\_google) | 6.50.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google_compute_external_vpn_gateway.peer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_external_vpn_gateway) | resource |
| [google_compute_ha_vpn_gateway.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_ha_vpn_gateway) | resource |
| [google_compute_router_interface.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router_interface) | resource |
| [google_compute_router_peer.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router_peer) | resource |
| [google_compute_vpn_tunnel.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_vpn_tunnel) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_advertise_mode"></a> [advertise\_mode](#input\_advertise\_mode) | DEFAULT = anuncia solo las subredes de esta VPC. CUSTOM = anuncia advertised\_ip\_ranges además de las subredes. | `string` | `"CUSTOM"` | no |
| <a name="input_advertised_ip_ranges"></a> [advertised\_ip\_ranges](#input\_advertised\_ip\_ranges) | Rangos extra que se anuncian por BGP en modo CUSTOM (p. ej. los /16 de los spokes y 35.199.192.0/19). | `list(string)` | `[]` | no |
| <a name="input_bgp_host_index"></a> [bgp\_host\_index](#input\_bgp\_host\_index) | Qué IP del /30 toma este lado: 1 o 2. El otro extremo usa la otra; así nunca chocan. | `number` | `1` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte (se aplican al gateway y a los túneles). | `map(string)` | n/a | yes |
| <a name="input_name_prefix"></a> [name\_prefix](#input\_name\_prefix) | Prefijo de nombres con el formato <empresa>-<entorno>-<dominio>, p. ej. bnt-common-net-hub. | `string` | n/a | yes |
| <a name="input_network_self_link"></a> [network\_self\_link](#input\_network\_self\_link) | Self-link de la VPC donde se crea el HA VPN gateway. | `string` | n/a | yes |
| <a name="input_peer"></a> [peer](#input\_peer) | Otro extremo de la VPN. gcp\_gateway = self-link de un HA VPN gateway de GCP (simulación). external\_ips = 1 o 2 IPs públicas del equipo de la oficina (VPN real). Se define solo uno. | <pre>object({<br/>    gcp_gateway  = optional(string)<br/>    external_ips = optional(list(string), [])<br/>  })</pre> | n/a | yes |
| <a name="input_peer_asn"></a> [peer\_asn](#input\_peer\_asn) | ASN privado del otro extremo de la sesión BGP. | `number` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde viven la VPC y el Cloud Router de este lado de la VPN. | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región de la VPN. Debe ser la misma del Cloud Router. | `string` | n/a | yes |
| <a name="input_router_name"></a> [router\_name](#input\_router\_name) | Nombre del Cloud Router existente donde se cuelgan las interfaces y sesiones BGP (no se crea aquí). | `string` | n/a | yes |
| <a name="input_shared_secret"></a> [shared\_secret](#input\_shared\_secret) | Secreto compartido IKE de los túneles. Se lee de Secret Manager (o random\_password en la simulación); nunca va en tfvars. | `string` | n/a | yes |
| <a name="input_tunnel_ranges"></a> [tunnel\_ranges](#input\_tunnel\_ranges) | Dos rangos /30 link-local, uno por túnel. Los dos extremos deben usar los mismos. | `list(string)` | <pre>[<br/>  "169.254.0.0/30",<br/>  "169.254.1.0/30"<br/>]</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_bgp_sessions"></a> [bgp\_sessions](#output\_bgp\_sessions) | Sesiones BGP por túnel: IP local, IP del peer y ASN del peer. |
| <a name="output_gateway_ips"></a> [gateway\_ips](#output\_gateway\_ips) | IPs públicas del HA VPN gateway (interfaz 0 y 1): se las das al equipo de la oficina. |
| <a name="output_gateway_self_link"></a> [gateway\_self\_link](#output\_gateway\_self\_link) | Self-link del HA VPN gateway; el otro extremo lo usa como peer (simulación). |
| <a name="output_tunnel_names"></a> [tunnel\_names](#output\_tunnel\_names) | Nombres de los dos túneles. |
<!-- END_TF_DOCS -->
