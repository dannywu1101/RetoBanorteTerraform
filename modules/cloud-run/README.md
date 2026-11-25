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
| [google_cloud_run_v2_service.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/cloud_run_v2_service) | resource |
| [google_cloud_run_v2_service_iam_member.invoker](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/cloud_run_v2_service_iam_member) | resource |
| [google_project_iam_member.sa](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_service_account.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account) | resource |
| [google_service_account_iam_member.apply_act_as](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account_iam_member) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_apply_service_account"></a> [apply\_service\_account](#input\_apply\_service\_account) | Correo de la cuenta que ejecuta terraform apply (salida apply\_service\_account de 0-bootstrap). Recibe roles/iam.serviceAccountUser solo sobre la cuenta del servicio que crea este módulo. | `string` | n/a | yes |
| <a name="input_container_port"></a> [container\_port](#input\_container\_port) | Puerto en el que escucha el contenedor. | `number` | `8080` | no |
| <a name="input_cpu"></a> [cpu](#input\_cpu) | Límite de CPU del contenedor (p. ej. 1 o 0.5). | `string` | `"1"` | no |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Impide borrar el servicio con terraform destroy. true por defecto; false en dev para poder apagar el sandbox. | `bool` | `true` | no |
| <a name="input_egress"></a> [egress](#input\_egress) | Tráfico de salida que pasa por la red del entorno: ALL\_TRAFFIC (todo, sale por el Cloud NAT del spoke) o PRIVATE\_RANGES\_ONLY. | `string` | `"ALL_TRAFFIC"` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_image"></a> [image](#input\_image) | Imagen de Artifact Registry por digest: <región>-docker.pkg.dev/<proyecto>/<repositorio>/<imagen>@sha256:<digest>. Solo valida la forma, no que exista ni que esté firmada. | `string` | n/a | yes |
| <a name="input_ingress"></a> [ingress](#input\_ingress) | Quién puede llegar al servicio: INGRESS\_TRAFFIC\_INTERNAL\_ONLY (la red del proyecto y un balanceador interno de aplicación) o INGRESS\_TRAFFIC\_INTERNAL\_LOAD\_BALANCER (además, internet a través de un balanceador externo de aplicación). | `string` | `"INGRESS_TRAFFIC_INTERNAL_ONLY"` | no |
| <a name="input_invoker_members"></a> [invoker\_members](#input\_invoker\_members) | Quién puede invocar el servicio: cuentas de servicio (serviceAccount:...) o grupos (group:...). Vacío = nadie puede llamarlo. Nunca allUsers, allAuthenticatedUsers ni personas. | `list(string)` | `[]` | no |
| <a name="input_kms_key"></a> [kms\_key](#input\_kms\_key) | Llave KMS que cifra la imagen del servicio (llave 'run' del keyring del entorno en 2-security). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_max_instances"></a> [max\_instances](#input\_max\_instances) | Instancias máximas. | `number` | `2` | no |
| <a name="input_memory"></a> [memory](#input\_memory) | Límite de memoria del contenedor (p. ej. 512Mi o 1Gi). | `string` | `"512Mi"` | no |
| <a name="input_min_instances"></a> [min\_instances](#input\_min\_instances) | Instancias mínimas siempre encendidas. 0 = escala a cero (no cuesta sin tráfico). | `number` | `0` | no |
| <a name="input_name"></a> [name](#input\_name) | Nombre corto del servicio. El servicio y su cuenta se llaman bnt-<entorno>-run-<nombre>. | `string` | n/a | yes |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID de la VPC del entorno, con la forma projects/<proyecto>/global/networks/<red> (salida network\_id de 3-networks). No un self-link. | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto donde vive el servicio (en sandbox, el mismo de la red). | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región del servicio. La llave KMS debe estar en la misma región. | `string` | `"us-central1"` | no |
| <a name="input_service_account_roles"></a> [service\_account\_roles](#input\_service\_account\_roles) | Roles del proyecto para la cuenta del servicio. Por defecto solo escribir logs y métricas y leer imágenes. | `set(string)` | <pre>[<br/>  "roles/logging.logWriter",<br/>  "roles/monitoring.metricWriter",<br/>  "roles/artifactregistry.reader"<br/>]</pre> | no |
| <a name="input_subnet_id"></a> [subnet\_id](#input\_subnet\_id) | ID de la subred donde Direct VPC egress crea la interfaz, con la forma projects/<proyecto>/regions/<región>/subnetworks/<subred> (salida subnets[...].id de 3-networks). No un self-link. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_id"></a> [id](#output\_id) | ID del servicio de Cloud Run. |
| <a name="output_image"></a> [image](#output\_image) | Imagen que corre el servicio, por digest. |
| <a name="output_invokers"></a> [invokers](#output\_invokers) | Quién puede invocar el servicio. |
| <a name="output_kms_key"></a> [kms\_key](#output\_kms\_key) | Llave KMS que cifra la imagen del servicio. |
| <a name="output_latest_ready_revision"></a> [latest\_ready\_revision](#output\_latest\_ready\_revision) | Última revisión lista del servicio. |
| <a name="output_name"></a> [name](#output\_name) | Nombre del servicio (bnt-<entorno>-run-<nombre>). |
| <a name="output_service_account_email"></a> [service\_account\_email](#output\_service\_account\_email) | Correo de la cuenta de servicio del servicio, para darle permisos sobre otros recursos. |
| <a name="output_uri"></a> [uri](#output\_uri) | URL *.run.app del servicio; con ingreso interno solo responde a quien llegue por la red privada. |
<!-- END_TF_DOCS -->