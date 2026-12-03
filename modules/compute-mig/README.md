# MIG regional de Compute Engine

El módulo crea VMs privadas con Shielded VM y discos de arranque con CMEK. La
imagen endurecida debe estar publicada con nombre inmutable y exponer
`GET /healthz` en el puerto 8080. La VPC debe permitir el acceso de las sondas de
Google y la llave debe admitir al agente de servicio de Compute Engine. El grupo
usa autoescalado por CPU y autorreparación basada en la salud de la aplicación.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_google"></a> [google](#requirement\_google) | ~> 6.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_google"></a> [google](#provider\_google) | 6.50.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [google_compute_health_check.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_health_check) | resource |
| [google_compute_instance_template.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance_template) | resource |
| [google_compute_region_autoscaler.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_autoscaler) | resource |
| [google_compute_region_instance_group_manager.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_instance_group_manager) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_kms_key"></a> [kms\_key](#input\_kms\_key) | ID de la llave regional CMEK con acceso del agente de Compute Engine. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias del proyecto. | `map(string)` | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | Nombre base del grupo de instancias. | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto donde se crea el grupo. | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región del grupo, de la subred y de la llave. | `string` | n/a | yes |
| <a name="input_source_image"></a> [source\_image](#input\_source\_image) | ID de la imagen endurecida e inmutable que ya sirve GET /healthz en el puerto 8080. | `string` | n/a | yes |
| <a name="input_subnetwork"></a> [subnetwork](#input\_subnetwork) | ID o self-link de la subred privada. | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_name"></a> [name](#output\_name) | Nombre del administrador regional del grupo. |
<!-- END_TF_DOCS -->
