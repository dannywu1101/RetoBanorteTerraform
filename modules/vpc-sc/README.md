# vpc-sc

Perímetro de VPC Service Controls para los proyectos de producción: restringe
las APIs de Google de datos (Cloud SQL, Storage, Redis, Filestore y Secret
Manager) para que solo se usen desde dentro.

- Va en **dry-run por defecto**: registra lo que bloquearía, sin bloquear.
- Crea la política de acceso de la organización o reusa una existente.
- Deja entrar solo a las cuentas de servicio de `ingress_identities`.

> Código **sin desplegar**: necesita una organización de GCP, que el proyecto no
> tiene. Los nombres de servicios, `RESTRICTED-SERVICES` y el comodín `*` de las
> reglas de entrada se cotejaron con la documentación el 2 dic 2026 (fuentes en
> `main.tf`); falta verlos en un apply real.
> VPC-SC protege las APIs de Google, no el tráfico del balanceador interno.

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
| [google_access_context_manager_access_policy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/access_context_manager_access_policy) | resource |
| [google_access_context_manager_service_perimeter.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/access_context_manager_service_perimeter) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_access_policy_id"></a> [access\_policy\_id](#input\_access\_policy\_id) | ID numérico de una política de acceso (Access Context Manager) ya existente. null = el módulo crea la política de la organización (solo puede existir una por organización). | `string` | `null` | no |
| <a name="input_dry_run"></a> [dry\_run](#input\_dry\_run) | true = el perímetro solo audita (spec con use\_explicit\_dry\_run\_spec; registra violaciones sin bloquear). false = lo aplica (status). | `bool` | `true` | no |
| <a name="input_ingress_identities"></a> [ingress\_identities](#input\_ingress\_identities) | Cuentas que pueden entrar al perímetro desde fuera (alias => serviceAccount:<correo>), por ejemplo la cuenta de apply del pipeline. Vacío = nadie entra. | `map(string)` | `{}` | no |
| <a name="input_organization_id"></a> [organization\_id](#input\_organization\_id) | ID numérico de la organización de GCP. TODO: depende de la decisión pendiente 3 de CLAUDE.md (ID real de la organización); no tiene valor por defecto. | `string` | n/a | yes |
| <a name="input_perimeter_name"></a> [perimeter\_name](#input\_perimeter\_name) | Nombre del perímetro de servicio. La API solo admite letras, dígitos y guion bajo, y debe empezar con letra (por eso no lleva guiones). | `string` | `"bnt_prod_perimeter"` | no |
| <a name="input_project_numbers"></a> [project\_numbers](#input\_project\_numbers) | Proyectos dentro del perímetro: alias => número de proyecto (no el ID). Normalmente solo los de prod; el número sale de 4-projects. | `map(string)` | n/a | yes |
| <a name="input_restricted_services"></a> [restricted\_services](#input\_restricted\_services) | APIs de Google que el perímetro restringe. Las cinco por defecto están en la lista oficial de productos soportados (cotejado el 2 dic 2026). | `set(string)` | <pre>[<br/>  "sqladmin.googleapis.com",<br/>  "storage.googleapis.com",<br/>  "redis.googleapis.com",<br/>  "file.googleapis.com",<br/>  "secretmanager.googleapis.com"<br/>]</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_access_policy_id"></a> [access\_policy\_id](#output\_access\_policy\_id) | ID numérico de la política de acceso que contiene el perímetro (la creada o la recibida). |
| <a name="output_dry_run"></a> [dry\_run](#output\_dry\_run) | true si el perímetro solo audita; false si bloquea. |
| <a name="output_perimeter_name"></a> [perimeter\_name](#output\_perimeter\_name) | Nombre del perímetro de servicio. |
<!-- END_TF_DOCS -->
