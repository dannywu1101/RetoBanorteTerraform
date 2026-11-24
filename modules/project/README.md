# project

Un proyecto de GCP con la convención `bnt-<folder_key>-<function>-<nn>`
(`sequence = null` omite el sufijo: `bnt-common-net-hub`).

- Sin red `default` (`auto_create_network = false`).
- Protegido contra borrado por defecto (`deletion_policy = "PREVENT"`).
- Habilita las APIs pedidas y no las deshabilita al destruir.
- Deshabilita la cuenta de servicio por defecto de Compute Engine (`DISABLE` con
  `REVERT`, igual que `stages/2-security/default-accounts.tf`).
- Se adjunta a una Shared VPC solo si se da `shared_vpc_host_project`.
- `labels.env` debe coincidir con `folder_key`.

> Código sin desplegar: hace falta una organización de GCP (carpeta y cuenta de
> facturación reales) y ninguna raíz lo usa todavía.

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
| [google_compute_shared_vpc_service_project.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_shared_vpc_service_project) | resource |
| [google_project.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project) | resource |
| [google_project_default_service_accounts.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_default_service_accounts) | resource |
| [google_project_service.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_service) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_apis"></a> [apis](#input\_apis) | APIs de Google que se habilitan en el proyecto. No se deshabilitan al destruir. | `set(string)` | `[]` | no |
| <a name="input_billing_account"></a> [billing\_account](#input\_billing\_account) | Cuenta de facturación, con el formato XXXXXX-XXXXXX-XXXXXX. TODO: valor real pendiente (CLAUDE.md, sección 7, punto 3). | `string` | n/a | yes |
| <a name="input_deletion_policy"></a> [deletion\_policy](#input\_deletion\_policy) | Qué pasa con el proyecto al destruirlo: PREVENT (lo impide), ABANDON (lo deja en GCP) o DELETE (lo borra). | `string` | `"PREVENT"` | no |
| <a name="input_folder_id"></a> [folder\_id](#input\_folder\_id) | Carpeta padre del proyecto, con el formato folders/<número>. TODO: el número real sale de 1-org (no existe organización aún). | `string` | n/a | yes |
| <a name="input_folder_key"></a> [folder\_key](#input\_folder\_key) | Clave de la carpeta donde vive el proyecto; forma parte del ID (bnt-<folder\_key>-<function>-<nn>). | `string` | n/a | yes |
| <a name="input_function"></a> [function](#input\_function) | Función del proyecto dentro del ID, p. ej. app o net-hub. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. labels.env debe coincidir con folder\_key. | `map(string)` | n/a | yes |
| <a name="input_sequence"></a> [sequence](#input\_sequence) | Número consecutivo del ID, con dos dígitos (01 a 99). null omite el sufijo (caso bnt-common-net-hub). | `number` | `1` | no |
| <a name="input_shared_vpc_host_project"></a> [shared\_vpc\_host\_project](#input\_shared\_vpc\_host\_project) | ID del proyecto host de Shared VPC al que se adjunta este proyecto. null no adjunta. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_enabled_apis"></a> [enabled\_apis](#output\_enabled\_apis) | APIs habilitadas en el proyecto. |
| <a name="output_project_id"></a> [project\_id](#output\_project\_id) | ID del proyecto (bnt-<carpeta>-<función>-<nn>). |
| <a name="output_project_number"></a> [project\_number](#output\_project\_number) | Número del proyecto; lo piden VPC Service Controls y los service agents. |
<!-- END_TF_DOCS -->
