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
| [google_compute_instance.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance) | resource |
| [google_project_iam_member.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_service_account.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account) | resource |
| [google_service_account_iam_member.apply_act_as](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account_iam_member) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_apply_service_account"></a> [apply\_service\_account](#input\_apply\_service\_account) | Correo de la cuenta que ejecuta terraform apply (salida apply\_service\_account de 0-bootstrap). Recibe roles/iam.serviceAccountUser solo sobre la cuenta de la VM que crea este módulo. | `string` | n/a | yes |
| <a name="input_boot_image"></a> [boot\_image](#input\_boot\_image) | Imagen del sistema. Con GPU hace falta una imagen que traiga los controladores de NVIDIA. | `string` | `"projects/debian-cloud/global/images/family/debian-12"` | no |
| <a name="input_disk_size_gb"></a> [disk\_size\_gb](#input\_disk\_size\_gb) | Tamaño del disco (sistema, Ollama y modelos). Cuenta contra la cuota SSD\_TOTAL\_GB de la región. | `number` | `50` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno: dev, qa o prod. Se usa en los nombres. | `string` | n/a | yes |
| <a name="input_gpu_count"></a> [gpu\_count](#input\_gpu\_count) | Número de GPU. 0 = solo CPU. | `number` | `0` | no |
| <a name="input_gpu_type"></a> [gpu\_type](#input\_gpu\_type) | Tipo de GPU (p. ej. nvidia-l4). null = solo CPU. Requiere cuota de GPU en el proyecto. | `string` | `null` | no |
| <a name="input_kms_key"></a> [kms\_key](#input\_kms\_key) | Llave KMS del disco. El agente de Compute Engine debe poder usarla (en 2-security es la llave gke, que ya cifra los discos de los nodos). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_machine_type"></a> [machine\_type](#input\_machine\_type) | Tipo de máquina. En CPU, 8 vCPU y 32 GB bastan para un modelo chico. Con GPU debe ser n1-* (T4) o g2-* (L4). | `string` | `"e2-standard-8"` | no |
| <a name="input_model"></a> [model](#input\_model) | Modelo que se descarga al arrancar, con el nombre del catálogo de Ollama. | `string` | `"llama3.2:3b"` | no |
| <a name="input_ollama_sha256"></a> [ollama\_sha256](#input\_ollama\_sha256) | SHA-256 del archivo ollama-linux-amd64.tar.zst de esa versión (campo digest del release en GitHub). | `string` | `"1df9d6228bac5a22e420b242708c0d10e5b886db97bab99d446a41760f4e79af"` | no |
| <a name="input_ollama_version"></a> [ollama\_version](#input\_ollama\_version) | Versión de Ollama a instalar (sin la v). Cambiarla junto con ollama\_sha256. | `string` | `"0.40.17"` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto de la VM. | `string` | n/a | yes |
| <a name="input_subnetwork"></a> [subnetwork](#input\_subnetwork) | Self-link de la subred del entorno (salida subnets[...].self\_link de 3-networks). | `string` | n/a | yes |
| <a name="input_zone"></a> [zone](#input\_zone) | Zona de la VM. Debe estar en la región de la subred y de la llave KMS. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_endpoint"></a> [endpoint](#output\_endpoint) | URL interna de la API de Ollama. Solo alcanzable desde la red del entorno. |
| <a name="output_instance_name"></a> [instance\_name](#output\_instance\_name) | Nombre de la VM. |
| <a name="output_internal_ip"></a> [internal\_ip](#output\_internal\_ip) | IP privada de la VM. |
| <a name="output_service_account"></a> [service\_account](#output\_service\_account) | Cuenta de servicio de la VM. |
| <a name="output_zone"></a> [zone](#output\_zone) | Zona de la VM. |
<!-- END_TF_DOCS -->