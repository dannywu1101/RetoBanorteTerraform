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
| [google_backup_dr_backup_plan.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/backup_dr_backup_plan) | resource |
| [google_backup_dr_backup_plan_association.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/backup_dr_backup_plan_association) | resource |
| [google_backup_dr_backup_vault.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/backup_dr_backup_vault) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_backup_start_hour"></a> [backup\_start\_hour](#input\_backup\_start\_hour) | Hora UTC (0 a 23) en que empieza la ventana diaria de respaldo. Sin valor por defecto: hay que decidirla. | `number` | n/a | yes |
| <a name="input_env"></a> [env](#input\_env) | Entorno (dev, qa o prod). Forma parte del nombre de la bóveda, el plan y la asociación: bnt-<entorno>-<función>. | `string` | n/a | yes |
| <a name="input_instance_id"></a> [instance\_id](#input\_instance\_id) | Nombre de la instancia PRIMARIA de Cloud SQL (salida instance\_name del módulo cloud-sql), no la ruta completa. No puede ser una réplica: Backup and DR no asocia réplicas. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. Se aplican a la bóveda; el plan y la asociación no admiten etiquetas. | `map(string)` | n/a | yes |
| <a name="input_pitr_log_retention_days"></a> [pitr\_log\_retention\_days](#input\_pitr\_log\_retention\_days) | Días que se guardan los registros de transacciones para la recuperación a un punto en el tiempo (PITR). En Backup and DR lo gobierna el plan, no la instancia. No puede superar retention\_days. | `number` | `7` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto de la instancia de Cloud SQL. La bóveda, el plan y la asociación se crean en este mismo proyecto. | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región de la instancia primaria. La bóveda, el plan y la asociación deben estar en la misma región que la instancia. | `string` | n/a | yes |
| <a name="input_retention_days"></a> [retention\_days](#input\_retention\_days) | Días que se conserva cada respaldo diario (30 días según CLAUDE.md, sección 3.6). No puede ser menor que vault\_min\_retention\_days. | `number` | `30` | no |
| <a name="input_vault_min_retention_days"></a> [vault\_min\_retention\_days](#input\_vault\_min\_retention\_days) | Retención mínima obligatoria de la bóveda, en días. Ningún respaldo puede borrarse antes; también impide borrar la bóveda mientras tenga respaldos vigentes. | `number` | `1` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_backup_plan_association_name"></a> [backup\_plan\_association\_name](#output\_backup\_plan\_association\_name) | Nombre completo de la asociación entre el plan y la instancia. |
| <a name="output_backup_plan_name"></a> [backup\_plan\_name](#output\_backup\_plan\_name) | Nombre completo del plan de respaldo. |
| <a name="output_backup_vault_id"></a> [backup\_vault\_id](#output\_backup\_vault\_id) | ID completo de la bóveda (projects/<proyecto>/locations/<región>/backupVaults/<nombre>). |
| <a name="output_backup_vault_service_account"></a> [backup\_vault\_service\_account](#output\_backup\_vault\_service\_account) | Cuenta de servicio de la bóveda. Si la instancia estuviera en OTRO proyecto, hay que darle roles/backupdr.cloudSqlOperator en ese proyecto; en el mismo proyecto no hace falta. |
<!-- END_TF_DOCS -->