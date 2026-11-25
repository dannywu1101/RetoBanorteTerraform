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
| [google_storage_bucket.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_force_destroy"></a> [force\_destroy](#input\_force\_destroy) | Permite borrar el bucket aunque tenga objetos. Solo para dev en sandbox; nunca en prod. Con `retention_policy` no sirve para los objetos que sigan dentro del plazo: GCS rechaza su borrado. | `bool` | `false` | no |
| <a name="input_kms_key"></a> [kms\_key](#input\_kms\_key) | Llave KMS del bucket (salida kms\_keys[...]["gcs"] de 2-security). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_location"></a> [location](#input\_location) | Región del bucket. Debe coincidir con la región de la llave KMS. | `string` | `"us-central1"` | no |
| <a name="input_name"></a> [name](#input\_name) | Nombre del bucket (único en todo GCS). Convención: bnt-<entorno>-app-<uso>-<número de proyecto>. | `string` | n/a | yes |
| <a name="input_noncurrent_versions"></a> [noncurrent\_versions](#input\_noncurrent\_versions) | Cuántas versiones anteriores de cada objeto se conservan antes de borrarlas. | `number` | `5` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto del bucket. | `string` | n/a | yes |
| <a name="input_retention_days"></a> [retention\_days](#input\_retention\_days) | Días que se conservan los objetos antes de borrarse (p. ej. 30 para logs). null = sin límite. | `number` | `null` | no |
| <a name="input_retention_policy"></a> [retention\_policy](#input\_retention\_policy) | Política de retención: `days` es el plazo en que ningún objeto se puede borrar ni sobrescribir; `is_locked = true` pone el candado (Bucket Lock), que es IRREVERSIBLE. null = sin política. | <pre>object({<br/>    days      = optional(number)<br/>    is_locked = optional(bool, false)<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_name"></a> [name](#output\_name) | Nombre del bucket. |
| <a name="output_retention_policy"></a> [retention\_policy](#output\_retention\_policy) | Política de retención del bucket: lista vacía si no tiene; si tiene, un elemento con `retention_period` (segundos) e `is_locked`. |
| <a name="output_url"></a> [url](#output\_url) | URL gs:// del bucket. |
<!-- END_TF_DOCS -->