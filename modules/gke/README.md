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
| [google_container_cluster.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_cluster) | resource |
| [google_project_iam_member.nodes](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_service_account.nodes](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account) | resource |
| [google_service_account_iam_member.apply_act_as](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account_iam_member) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_apply_service_account"></a> [apply\_service\_account](#input\_apply\_service\_account) | Correo de la cuenta que ejecuta terraform apply (salida apply\_service\_account de 0-bootstrap). Recibe roles/iam.serviceAccountUser solo sobre la cuenta de los nodos que crea este módulo. | `string` | n/a | yes |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Impide borrar el clúster con terraform destroy. true en prod; false en dev para poder apagar el sandbox. | `bool` | `true` | no |
| <a name="input_dns_endpoint_external_access"></a> [dns\_endpoint\_external\_access](#input\_dns\_endpoint\_external\_access) | Permite llegar al plano de control por su endpoint DNS desde fuera de Google Cloud (p. ej. GitHub Actions). El acceso se sigue controlando con IAM; el endpoint por IP no cambia. false = solo desde dentro de Google Cloud. | `bool` | `false` | no |
| <a name="input_encrypt_boot_disks"></a> [encrypt\_boot\_disks](#input\_encrypt\_boot\_disks) | Cifra los discos de arranque de Autopilot con secrets_kms_key. Se configura al crear el clúster. | `bool` | `false` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_master_authorized_cidrs"></a> [master\_authorized\_cidrs](#input\_master\_authorized\_cidrs) | Rangos que pueden hablar con el plano de control del clúster. Vacío = solo desde dentro de Google (el pipeline usa la API de GKE, no kubectl). | `list(string)` | `[]` | no |
| <a name="input_name_suffix"></a> [name\_suffix](#input\_name\_suffix) | Sufijo opcional del nombre del clúster (bnt-<env>-app-gke-<sufijo>) y de la cuenta de sus nodos. Vacío = nombres de la convención. | `string` | `""` | no |
| <a name="input_network_self_link"></a> [network\_self\_link](#input\_network\_self\_link) | Self-link de la VPC del entorno (salida network\_self\_link de 3-networks). | `string` | n/a | yes |
| <a name="input_pods_range_name"></a> [pods\_range\_name](#input\_pods\_range\_name) | Nombre del rango secundario para los pods (reservado en 3-networks). | `string` | `"gke-pods"` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto donde vive el clúster (en sandbox, el mismo de la red). | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región del clúster regional (Autopilot siempre es regional). | `string` | `"us-central1"` | no |
| <a name="input_release_channel"></a> [release\_channel](#input\_release\_channel) | Canal de versiones de GKE: REGULAR (recomendado) o STABLE. | `string` | `"REGULAR"` | no |
| <a name="input_secrets_kms_key"></a> [secrets\_kms\_key](#input\_secrets\_kms\_key) | Llave KMS (salida kms\_keys[...]["gke"] de 2-security) que cifra los Secrets de Kubernetes en etcd. | `string` | n/a | yes |
| <a name="input_services_range_name"></a> [services\_range\_name](#input\_services\_range\_name) | Nombre del rango secundario para los services (reservado en 3-networks). | `string` | `"gke-services"` | no |
| <a name="input_subnet_self_link"></a> [subnet\_self\_link](#input\_subnet\_self\_link) | Self-link de la subred donde viven los nodos (salida subnets[...].self\_link de 3-networks). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_id"></a> [cluster\_id](#output\_cluster\_id) | ID del clúster. |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | Nombre del clúster. |
| <a name="output_control_plane_access"></a> [control\_plane\_access](#output\_control\_plane\_access) | Acceso al plano de control: dns\_external\_traffic (el endpoint DNS acepta tráfico desde fuera de Google Cloud) y authorized\_cidrs (número de redes autorizadas en el endpoint por IP). |
| <a name="output_dns_endpoint"></a> [dns\_endpoint](#output\_dns\_endpoint) | Endpoint DNS del plano de control (para kubectl con identidad de Google). |
| <a name="output_node_service_account"></a> [node\_service\_account](#output\_node\_service\_account) | Cuenta de servicio de los nodos. |
| <a name="output_pods_cidr"></a> [pods\_cidr](#output\_pods\_cidr) | Rango de IP de los pods, leído del clúster (el rango secundario de pods\_range\_name). |
| <a name="output_workload_identity_pool"></a> [workload\_identity\_pool](#output\_workload\_identity\_pool) | Pool de Workload Identity del clúster (<proyecto>.svc.id.goog); lo usan las cuentas de las aplicaciones. |
<!-- END_TF_DOCS -->