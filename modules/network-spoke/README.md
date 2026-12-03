# network-spoke

VPC de un entorno (dev, qa o prod) de la topología hub-and-spoke (Diagrama 2).

Crea la VPC `bnt-<env>-net-spoke-vpc` con:

- subredes con Private Google Access, flow logs y rangos secundarios para GKE;
- subredes proxy-only para los balanceadores internos L7;
- Cloud Router + Cloud NAT por región (ver `docs/adr/0002-nat-por-spoke.md`);
- rango y conexión de Private Service Access para Cloud SQL, Memorystore y Filestore;
- peering en ambos sentidos con el hub;
- Shared VPC host opcional (modo landing zone).

Valida que ningún rango se solape con el hub, con on-prem ni con otros entornos.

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
| [google_compute_global_address.psa](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_global_address) | resource |
| [google_compute_network.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network) | resource |
| [google_compute_network_peering.hub_to_spoke](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_peering) | resource |
| [google_compute_network_peering.spoke_to_hub](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_peering) | resource |
| [google_compute_router.nat](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router) | resource |
| [google_compute_router_nat.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router_nat) | resource |
| [google_compute_shared_vpc_host_project.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_shared_vpc_host_project) | resource |
| [google_compute_subnetwork.proxy_only](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_subnetwork) | resource |
| [google_compute_subnetwork.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_subnetwork) | resource |
| [google_dns_policy.logging](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_policy) | resource |
| [google_service_networking_connection.psa](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_networking_connection) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- |:--------:|
| <a name="input_additional_psa_range_names"></a> [additional\_psa\_range\_names](#input\_additional\_psa\_range\_names) | Nombres de rangos adicionales reservados para la conexión de Private Service Access. | `list(string)` | `[]` | no |
| <a name="input_enable_dns_logging"></a> [enable\_dns\_logging](#input\_enable\_dns\_logging) | Crea una política de DNS que registra las consultas de la VPC del spoke (control CIS 2.12). Apagarlo deja al spoke sin logs de DNS. | `bool` | `true` | no |
| <a name="input_enable_shared_vpc_host"></a> [enable\_shared\_vpc\_host](#input\_enable\_shared\_vpc\_host) | Convierte el proyecto en host de Shared VPC. Solo en modo landing zone: en sandbox hub y spokes comparten proyecto. | `bool` | `false` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno del spoke: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_flow_log_sampling"></a> [flow\_log\_sampling](#input\_flow\_log\_sampling) | Fracción de flujos que se registran en VPC Flow Logs. 1.0 (todos) cumple el control CIS 3.8; se puede bajar hasta 0.5, el mínimo de la especificación de Banorte, y entonces el control deja de cumplirse. | `number` | `1` | no |
| <a name="input_hub_cidr"></a> [hub\_cidr](#input\_hub\_cidr) | Bloque del hub. Solo se usa para validar que el spoke no se solape con él. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_hub_network_name"></a> [hub\_network\_name](#input\_hub\_network\_name) | Nombre de la VPC del hub; se usa para nombrar el peering del lado hub. | `string` | n/a | yes |
| <a name="input_hub_network_self_link"></a> [hub\_network\_self\_link](#input\_hub\_network\_self\_link) | Self-link de la VPC del hub (salida network\_self\_link del módulo network-hub). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. Se aplican a los recursos que las soportan. | `map(string)` | n/a | yes |
| <a name="input_onprem_cidrs"></a> [onprem\_cidrs](#input\_onprem\_cidrs) | Bloques de las oficinas y el datacenter on-prem. Solo se usan para validar que no haya solapamiento. | `list(string)` | <pre>[<br/>  "192.168.0.0/16"<br/>]</pre> | no |
| <a name="input_other_env_cidrs"></a> [other\_env\_cidrs](#input\_other\_env\_cidrs) | Bloques /16 de los demás entornos. Solo se usan para validar que no haya solapamiento. | `list(string)` | `[]` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde vive la VPC del spoke. En modo sandbox es el mismo proyecto que el hub. | `string` | n/a | yes |
| <a name="input_proxy_only_subnets"></a> [proxy\_only\_subnets](#input\_proxy\_only\_subnets) | Subredes proxy-only para los balanceadores internos L7 (propósito REGIONAL\_MANAGED\_PROXY). Llave = alias de región. | <pre>map(object({<br/>    region = string<br/>    cidr   = string<br/>  }))</pre> | `{}` | no |
| <a name="input_psa_cidr"></a> [psa\_cidr](#input\_psa\_cidr) | Rango reservado para Private Service Access (Cloud SQL, Memorystore, Filestore). null = no se crea la conexión. | `string` | `null` | no |
| <a name="input_subnets"></a> [subnets](#input\_subnets) | Subredes del spoke. La llave es un alias corto de la región (p. ej. usc1). secondary\_ranges son los rangos alias para GKE (nombre => CIDR). | <pre>map(object({<br/>    region           = string<br/>    cidr             = string<br/>    secondary_ranges = optional(map(string), {})<br/>  }))</pre> | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_dns_logging_policy_name"></a> [dns\_logging\_policy\_name](#output\_dns\_logging\_policy\_name) | Nombre de la política de DNS que registra las consultas del spoke (null si enable\_dns\_logging = false). |
| <a name="output_nat_names"></a> [nat\_names](#output\_nat\_names) | Nombre del Cloud NAT por región. |
| <a name="output_network_id"></a> [network\_id](#output\_network\_id) | ID de la VPC del spoke. |
| <a name="output_network_name"></a> [network\_name](#output\_network\_name) | Nombre de la VPC del spoke. |
| <a name="output_network_self_link"></a> [network\_self\_link](#output\_network\_self\_link) | Self-link de la VPC del spoke. |
| <a name="output_peering_names"></a> [peering\_names](#output\_peering\_names) | Nombres de los dos lados del peering con el hub. |
| <a name="output_proxy_only_subnets"></a> [proxy\_only\_subnets](#output\_proxy\_only\_subnets) | Subredes proxy-only por alias: id, self\_link, nombre, región y CIDR. |
| <a name="output_psa_connection_peering"></a> [psa\_connection\_peering](#output\_psa\_connection\_peering) | Nombre del peering de Private Service Access, o null si no se creó. Cloud SQL y Memorystore deben depender de esta conexión. |
| <a name="output_psa_range_name"></a> [psa\_range\_name](#output\_psa\_range\_name) | Nombre del rango reservado para Private Service Access, o null si no se creó. |
| <a name="output_shared_vpc_host_enabled"></a> [shared\_vpc\_host\_enabled](#output\_shared\_vpc\_host\_enabled) | Indica si el proyecto quedó como host de Shared VPC. |
| <a name="output_subnets"></a> [subnets](#output\_subnets) | Subredes por alias: id, self\_link, nombre, región, CIDR y nombres de los rangos secundarios (para GKE). |
<!-- END_TF_DOCS -->
