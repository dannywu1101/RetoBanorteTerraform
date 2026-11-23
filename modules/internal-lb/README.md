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
| [google_compute_address.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_address) | resource |
| [google_compute_forwarding_rule.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_forwarding_rule) | resource |
| [google_compute_region_backend_service.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_backend_service) | resource |
| [google_compute_region_health_check.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_health_check) | resource |
| [google_compute_region_target_http_proxy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_target_http_proxy) | resource |
| [google_compute_region_target_https_proxy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_target_https_proxy) | resource |
| [google_compute_region_url_map.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_url_map) | resource |
| [terraform_data.proxy_only_ready](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_allow_global_access"></a> [allow\_global\_access](#input\_allow\_global\_access) | Permite clientes de otras regiones (por ejemplo las oficinas por HA VPN). | `bool` | `false` | no |
| <a name="input_allow_plain_http"></a> [allow\_plain\_http](#input\_allow\_plain\_http) | Crea además (o en lugar de HTTPS) un listener HTTP en el puerto 80. Solo para pruebas en dev mientras no haya certificado. | `bool` | `false` | no |
| <a name="input_backend_protocol"></a> [backend\_protocol](#input\_backend\_protocol) | Protocolo entre el balanceador y los backends. | `string` | `"HTTP"` | no |
| <a name="input_backend_type"></a> [backend\_type](#input\_backend\_type) | Tipo de backend: zonal\_neg (NEG zonales de GKE, con health check) o serverless\_neg (Cloud Run, sin health check). | `string` | `"zonal_neg"` | no |
| <a name="input_backends"></a> [backends](#input\_backends) | NEG ya creados que reciben el tráfico (el módulo no los crea). Llave = alias; group = ID o self-link del NEG. max\_rate\_per\_endpoint es obligatorio con zonal\_neg y se ignora con serverless\_neg. | <pre>map(object({<br/>    group                 = string<br/>    max_rate_per_endpoint = optional(number)<br/>  }))</pre> | n/a | yes |
| <a name="input_env"></a> [env](#input\_env) | Entorno del balanceador: dev, qa o prod. Se usa en los nombres (bnt-<env>-<name>-ilb-*). | `string` | n/a | yes |
| <a name="input_health_check"></a> [health\_check](#input\_health\_check) | Health check HTTP de los backends: obligatorio con zonal\_neg y debe ser null con serverless\_neg (no lo admite). | <pre>object({<br/>    port         = number<br/>    request_path = optional(string, "/")<br/>  })</pre> | `null` | no |
| <a name="input_https_certificates"></a> [https\_certificates](#input\_https\_certificates) | Certificados regionales de Certificate Manager para el listener HTTPS, con formato projects/<proyecto>/locations/<región>/certificates/<nombre>. TODO(Banorte): certificado y dominio. | `list(string)` | `[]` | no |
| <a name="input_ip_address"></a> [ip\_address](#input\_ip\_address) | IP privada fija del balanceador dentro de la subred. null = la asigna Google. | `string` | `null` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. Se aplican a los recursos que las admiten (dirección y reglas de reenvío). | `map(string)` | n/a | yes |
| <a name="input_log_sample_rate"></a> [log\_sample\_rate](#input\_log\_sample\_rate) | Fracción de solicitudes que se registran en los logs del backend. | `number` | `1` | no |
| <a name="input_name"></a> [name](#input\_name) | Función del balanceador dentro del nombre (bnt-<env>-<name>-ilb-*). | `string` | `"app"` | no |
| <a name="input_network"></a> [network](#input\_network) | VPC del balanceador (salida network\_self\_link de network-spoke). | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto donde se crea el balanceador. | `string` | n/a | yes |
| <a name="input_proxy_only_subnet"></a> [proxy\_only\_subnet](#input\_proxy\_only\_subnet) | Subred proxy-only que ya creó network-spoke (salida proxy\_only\_subnets[alias]). El módulo no la crea: solo comprueba que sea de la misma región y ordena el despliegue después de ella. | <pre>object({<br/>    id     = string<br/>    region = string<br/>    cidr   = string<br/>  })</pre> | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región del balanceador. Debe coincidir con la de la subred, la subred proxy-only y los backends. | `string` | `"us-central1"` | no |
| <a name="input_ssl_policy"></a> [ssl\_policy](#input\_ssl\_policy) | ID de una política SSL regional (versión mínima de TLS) para el listener HTTPS. null = la de Google por defecto. | `string` | `null` | no |
| <a name="input_subnetwork"></a> [subnetwork](#input\_subnetwork) | Subred donde vive la IP del balanceador (salida subnets[alias].self\_link de network-spoke). | `string` | n/a | yes |
| <a name="input_timeout_sec"></a> [timeout\_sec](#input\_timeout\_sec) | Tiempo máximo de respuesta de los backends, en segundos. | `number` | `30` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_backend_groups"></a> [backend\_groups](#output\_backend\_groups) | NEG que reciben el tráfico del servicio de backend. |
| <a name="output_backend_service_id"></a> [backend\_service\_id](#output\_backend\_service\_id) | ID del servicio de backend. |
| <a name="output_forwarding_rule_ids"></a> [forwarding\_rule\_ids](#output\_forwarding\_rule\_ids) | IDs de las reglas de reenvío por listener (http, https). |
| <a name="output_health_check_id"></a> [health\_check\_id](#output\_health\_check\_id) | ID del health check, o null con NEG serverless. |
| <a name="output_ip_address"></a> [ip\_address](#output\_ip\_address) | IP privada del balanceador. |
| <a name="output_network"></a> [network](#output\_network) | VPC de las reglas de reenvío del balanceador. |
| <a name="output_proxy_only_subnet_id"></a> [proxy\_only\_subnet\_id](#output\_proxy\_only\_subnet\_id) | ID de la subred proxy-only a la que se encadena el despliegue. |
| <a name="output_subnetwork"></a> [subnetwork](#output\_subnetwork) | Subred de la que sale la IP del balanceador. |
| <a name="output_url_map_id"></a> [url\_map\_id](#output\_url\_map\_id) | ID del mapa de URL. |
<!-- END_TF_DOCS -->