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
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google_filestore_instance.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/filestore_instance) | resource |
| [terraform_data.psa](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_access_mode"></a> [access\_mode](#input\_access\_mode) | Acceso de los clientes al recurso compartido: READ\_WRITE o READ\_ONLY. | `string` | `"READ_WRITE"` | no |
| <a name="input_capacity_gb"></a> [capacity\_gb](#input\_capacity\_gb) | Capacidad del recurso compartido en GiB. Mínimo 1024 (1 TiB); el costo es alto y no se puede reducir sin recrear la instancia. | `number` | `1024` | no |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Protege la instancia contra borrado. Solo se apaga en dev del sandbox para poder destruirla; nunca en prod. | `bool` | `true` | no |
| <a name="input_file_share_name"></a> [file\_share\_name](#input\_file\_share\_name) | Nombre del recurso compartido NFS (hasta 16 caracteres). | `string` | `"share"` | no |
| <a name="input_kms_key"></a> [kms\_key](#input\_kms\_key) | Llave KMS de la instancia, en la misma región que location. TODO: 2-security todavía no tiene llave ni permiso para Filestore. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_location"></a> [location](#input\_location) | Zona (nivel ZONAL, p. ej. us-central1-a) o región (REGIONAL y ENTERPRISE, p. ej. us-east4). Solo us-central1 y us-east4. Debe coincidir con la región de la llave KMS. | `string` | `"us-central1-a"` | no |
| <a name="input_name"></a> [name](#input\_name) | Nombre de la instancia. Convención: bnt-<entorno>-app-<función>. | `string` | n/a | yes |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID completo de la VPC del entorno (salida network\_id de 3-networks). La instancia solo tendrá IP privada en esta red. | `string` | n/a | yes |
| <a name="input_nfs_ip_ranges"></a> [nfs\_ip\_ranges](#input\_nfs\_ip\_ranges) | Rangos CIDR privados que pueden montar el NFS. Filestore controla el acceso por IP, no por IAM. | `list(string)` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto de la instancia (en sandbox, el mismo de la red). | `string` | n/a | yes |
| <a name="input_psa_connection"></a> [psa\_connection](#input\_psa\_connection) | Nombre del peering de Private Service Access (salida psa\_connection\_peering de 3-networks). Garantiza que la conexión exista antes de crear la instancia. | `string` | n/a | yes |
| <a name="input_squash_mode"></a> [squash\_mode](#input\_squash\_mode) | ROOT\_SQUASH (el root del cliente pierde privilegios, recomendado) o NO\_ROOT\_SQUASH. | `string` | `"ROOT_SQUASH"` | no |
| <a name="input_tier"></a> [tier](#input\_tier) | Nivel de servicio. ZONAL (1 TiB mínimo, el más barato que se permite), REGIONAL o ENTERPRISE. Los niveles BASIC\_* quedan fuera porque se asume que no admiten CMEK. | `string` | `"ZONAL"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_export_path"></a> [export\_path](#output\_export\_path) | Ruta para montar por NFS: <ip>:/<recurso compartido> (se conoce al crear la instancia). |
| <a name="output_file_share_name"></a> [file\_share\_name](#output\_file\_share\_name) | Nombre del recurso compartido NFS. |
| <a name="output_id"></a> [id](#output\_id) | ID completo de la instancia. |
| <a name="output_ip_address"></a> [ip\_address](#output\_ip\_address) | IP privada de la instancia (se conoce al crearla). |
| <a name="output_name"></a> [name](#output\_name) | Nombre de la instancia. |
<!-- END_TF_DOCS -->