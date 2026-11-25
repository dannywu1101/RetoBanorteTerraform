<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11 |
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
| [google_redis_instance.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/redis_instance) | resource |
| [google_secret_manager_secret.auth](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret) | resource |
| [google_secret_manager_secret_iam_member.auth_accessor](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret_iam_member) | resource |
| [google_secret_manager_secret_version.auth](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret_version) | resource |
| [terraform_data.psa](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_auth_enabled"></a> [auth\_enabled](#input\_auth\_enabled) | Activa AUTH (contraseña). La contraseña generada queda en el estado de Terraform y el módulo no la expone (ADR 0017). | `bool` | `true` | no |
| <a name="input_auth_secret_accessors"></a> [auth\_secret\_accessors](#input\_auth\_secret\_accessors) | Cuentas de servicio que pueden leer el secreto con la contraseña, como alias => "serviceAccount:<correo>". Reciben roles/secretmanager.secretAccessor solo sobre ese secreto. | `map(string)` | `{}` | no |
| <a name="input_auth_secret_kms_key"></a> [auth\_secret\_kms\_key](#input\_auth\_secret\_kms\_key) | Llave KMS del secreto con la contraseña de AUTH, en la región de la instancia (salida kms\_keys["<env>-usc1"]["secrets"] de 2-security). null = no se crea el secreto. | `string` | `null` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_high_availability"></a> [high\_availability](#input\_high\_availability) | true = STANDARD\_HA, con réplica en otra zona y failover automático (prod). false = BASIC, instancia única (dev). | `bool` | `false` | no |
| <a name="input_kms_key"></a> [kms\_key](#input\_kms\_key) | Llave KMS de la instancia, en la misma región que ella (salida kms\_keys["<env>-usc1"]["redis"] de 2-security). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_maintenance_window"></a> [maintenance\_window](#input\_maintenance\_window) | Ventana semanal de mantenimiento (hora en UTC). Por defecto, domingo 09:00 UTC (03:00 en Ciudad de México), igual que cloud-sql. | <pre>object({<br/>    day  = string<br/>    hour = number<br/>  })</pre> | <pre>{<br/>  "day": "SUNDAY",<br/>  "hour": 9<br/>}</pre> | no |
| <a name="input_memory_size_gb"></a> [memory\_size\_gb](#input\_memory\_size\_gb) | Memoria de la instancia en GB. 1 GB para dev (barato). | `number` | `1` | no |
| <a name="input_name_suffix"></a> [name\_suffix](#input\_name\_suffix) | Sufijo opcional del nombre de la instancia (bnt-<env>-app-redis-<sufijo>). Vacío = nombre de la convención. | `string` | `""` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID de la VPC del entorno (salida network\_id de 3-networks). La instancia solo tendrá IP privada en esta red. | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto de la instancia (en sandbox, el mismo de la red). | `string` | n/a | yes |
| <a name="input_psa_connection"></a> [psa\_connection](#input\_psa\_connection) | Nombre del peering de Private Service Access (salida psa\_connection\_peering de 3-networks). Garantiza que la conexión exista antes de crear la instancia. | `string` | n/a | yes |
| <a name="input_redis_version"></a> [redis\_version](#input\_redis\_version) | Versión de Redis (formato REDIS\_<mayor>\_<menor>). REDIS\_7\_2 comprobada en dev el 23 nov 2026. | `string` | `"REDIS_7_2"` | no |
| <a name="input_region"></a> [region](#input\_region) | Región de la instancia. | `string` | `"us-central1"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_auth_secret_accessors"></a> [auth\_secret\_accessors](#output\_auth\_secret\_accessors) | Quién puede leer el secreto de la contraseña, como alias => miembro (vacío si no se creó). |
| <a name="output_auth_secret_id"></a> [auth\_secret\_id](#output\_auth\_secret\_id) | Nombre del secreto de Secret Manager con la contraseña de AUTH (nunca su valor). null si no se creó. |
| <a name="output_auth_secret_kms_key"></a> [auth\_secret\_kms\_key](#output\_auth\_secret\_kms\_key) | Llave KMS que cifra el secreto de la contraseña (null si no se creó). |
| <a name="output_host"></a> [host](#output\_host) | IP privada del endpoint principal. |
| <a name="output_id"></a> [id](#output\_id) | ID completo de la instancia de Redis. |
| <a name="output_kms_key"></a> [kms\_key](#output\_kms\_key) | Llave KMS que cifra la instancia. |
| <a name="output_name"></a> [name](#output\_name) | Nombre de la instancia (bnt-<entorno>-app-redis[-sufijo]). |
| <a name="output_network"></a> [network](#output\_network) | VPC desde la que se alcanza la instancia. |
| <a name="output_port"></a> [port](#output\_port) | Puerto del endpoint principal. |
| <a name="output_server_ca_certs"></a> [server\_ca\_certs](#output\_server\_ca\_certs) | Certificados de la CA de la instancia, para validar TLS desde los clientes (son públicos). |
<!-- END_TF_DOCS -->