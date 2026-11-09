# dns

DNS de un entorno (flujo 4 del Diagrama 2).

| Zona | Dominio | Para qué |
|---|---|---|
| Privada | `<env>.gcp.bnt.internal.` | Nombres de las cargas del entorno. Visible para el spoke y el hub. |
| googleapis | `googleapis.com.` | Manda las APIs de Google a la VIP privada (`restricted` o `private`). |
| Peering | dominio on-prem | Delega en el hub, que reenvía al DNS de la oficina. |

La zona de reenvío a la oficina y la política de reenvío entrante viven en el
módulo `network-hub`: se configuran una sola vez y los spokes llegan a ellas
por peering DNS.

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
| [google_dns_managed_zone.googleapis](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_managed_zone) | resource |
| [google_dns_managed_zone.onprem_peering](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_managed_zone) | resource |
| [google_dns_managed_zone.private](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_managed_zone) | resource |
| [google_dns_record_set.googleapis_vip](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_record_set) | resource |
| [google_dns_record_set.googleapis_wildcard](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_record_set) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_env"></a> [env](#input\_env) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_googleapis_vip"></a> [googleapis\_vip](#input\_googleapis\_vip) | VIP privada para las APIs de Google: 'restricted' (compatible con VPC-SC) o 'private'. | `string` | `"restricted"` | no |
| <a name="input_hub_network_id"></a> [hub\_network\_id](#input\_hub\_network\_id) | ID de la VPC del hub. Se usa para que la oficina resuelva la zona del entorno y como destino del peering DNS. null = sin integración con el hub. | `string` | `null` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID de la VPC del entorno (projects/<p>/global/networks/<n>). | `string` | n/a | yes |
| <a name="input_onprem_dns_domain"></a> [onprem\_dns\_domain](#input\_onprem\_dns\_domain) | Dominio DNS on-prem (con punto final). Si se define, se crea una zona de peering hacia el hub, que es quien reenvía a la oficina. null = sin zona de peering. | `string` | `null` | no |
| <a name="input_private_zone_domain"></a> [private\_zone\_domain](#input\_private\_zone\_domain) | Dominio de la zona privada del entorno, con punto final. null = <env>.gcp.bnt.internal. | `string` | `null` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crean las zonas DNS (el de la VPC del entorno). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_googleapis_zone_name"></a> [googleapis\_zone\_name](#output\_googleapis\_zone\_name) | Nombre de la zona privada googleapis.com. |
| <a name="output_onprem_peering_zone_name"></a> [onprem\_peering\_zone\_name](#output\_onprem\_peering\_zone\_name) | Nombre de la zona de peering hacia el hub, o null si no hay dominio on-prem. |
| <a name="output_private_zone_dns_name"></a> [private\_zone\_dns\_name](#output\_private\_zone\_dns\_name) | Dominio de la zona privada del entorno. |
| <a name="output_private_zone_name"></a> [private\_zone\_name](#output\_private\_zone\_name) | Nombre de la zona privada del entorno; aquí se crean los registros de las cargas. |
<!-- END_TF_DOCS -->
