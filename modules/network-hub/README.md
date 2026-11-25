# network-hub

VPC del hub de la topología hub-and-spoke (Diagrama 2 del equipo).

Crea la VPC `bnt-common-net-hub-vpc`, sus subredes (con Private Google Access y
flow logs), el Cloud Router donde termina la HA VPN, la zona de reenvío DNS hacia
la oficina y la política de reenvío entrante.

No crea Cloud NAT: el NAT de un hub no da servicio a VPC conectadas por peering,
así que va en cada spoke (ver `docs/adr/0002-nat-por-spoke.md`).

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
| [google_compute_network.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network) | resource |
| [google_compute_route.googleapis](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_route) | resource |
| [google_compute_router.vpn](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router) | resource |
| [google_compute_subnetwork.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_subnetwork) | resource |
| [google_dns_managed_zone.onprem_forwarding](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_managed_zone) | resource |
| [google_dns_policy.inbound](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_flow_log_sampling"></a> [flow\_log\_sampling](#input\_flow\_log\_sampling) | Fracción de flujos que se registran en VPC Flow Logs. 1.0 (todos) cumple el control CIS 3.8; se puede bajar hasta 0.5, el mínimo de la especificación de Banorte, y entonces el control deja de cumplirse. | `number` | `1` | no |
| <a name="input_googleapis_vip"></a> [googleapis\_vip](#input\_googleapis\_vip) | VIP privada para las APIs de Google: 'restricted' (compatible con VPC-SC) o 'private'. | `string` | `"restricted"` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. Se aplican a los recursos que las soportan. | `map(string)` | n/a | yes |
| <a name="input_name_prefix"></a> [name\_prefix](#input\_name\_prefix) | Prefijo de nombres con el formato <empresa>-<entorno>-<dominio>-<recurso>. | `string` | `"bnt-common-net-hub"` | no |
| <a name="input_onprem_cidrs"></a> [onprem\_cidrs](#input\_onprem\_cidrs) | Bloques de las oficinas y el datacenter on-prem. Solo se usan para validar que el hub no se solape con ellos. | `list(string)` | <pre>[<br/>  "192.168.0.0/16"<br/>]</pre> | no |
| <a name="input_onprem_dns_domain"></a> [onprem\_dns\_domain](#input\_onprem\_dns\_domain) | Dominio DNS on-prem que se reenvía a la oficina (con punto final, p. ej. 'banorte.onprem.'). null = no se crea la zona de reenvío. | `string` | `null` | no |
| <a name="input_onprem_dns_servers"></a> [onprem\_dns\_servers](#input\_onprem\_dns\_servers) | IPs de los servidores DNS de la oficina, destino de la zona de reenvío. | `list(string)` | `[]` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde vive la VPC del hub (bnt-common-net-hub en modo landing zone). | `string` | n/a | yes |
| <a name="input_router_asn"></a> [router\_asn](#input\_router\_asn) | ASN privado del Cloud Router del hub (lado GCP de la sesión BGP). | `number` | `64514` | no |
| <a name="input_router_region"></a> [router\_region](#input\_router\_region) | Región del Cloud Router que terminará los túneles de la HA VPN. | `string` | `"us-central1"` | no |
| <a name="input_subnets"></a> [subnets](#input\_subnets) | Subredes del hub. La llave es un alias corto de la región (p. ej. usc1) y se usa en el nombre. | <pre>map(object({<br/>    region = string<br/>    cidr   = string<br/>  }))</pre> | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_dns_inbound_policy_name"></a> [dns\_inbound\_policy\_name](#output\_dns\_inbound\_policy\_name) | Nombre de la política DNS de reenvío entrante. |
| <a name="output_network_id"></a> [network\_id](#output\_network\_id) | ID de la VPC del hub. |
| <a name="output_network_name"></a> [network\_name](#output\_network\_name) | Nombre de la VPC del hub. |
| <a name="output_network_self_link"></a> [network\_self\_link](#output\_network\_self\_link) | Self-link de la VPC del hub; lo usan los spokes para el peering. |
| <a name="output_onprem_forwarding_zone_name"></a> [onprem\_forwarding\_zone\_name](#output\_onprem\_forwarding\_zone\_name) | Nombre de la zona de reenvío al DNS on-prem, o null si aún no se define el dominio. |
| <a name="output_router_name"></a> [router\_name](#output\_router\_name) | Nombre del Cloud Router del hub (para la HA VPN). |
| <a name="output_router_region"></a> [router\_region](#output\_router\_region) | Región del Cloud Router del hub. |
| <a name="output_subnets"></a> [subnets](#output\_subnets) | Subredes del hub por alias: id, self\_link, nombre, región y CIDR. |
<!-- END_TF_DOCS -->
