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
| [google_sql_database.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_database) | resource |
| [google_sql_database_instance.dr_replica](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_database_instance) | resource |
| [google_sql_database_instance.primary](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_database_instance) | resource |
| [google_sql_user.iam](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_user) | resource |
| [terraform_data.psa](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_backup_retention_count"></a> [backup\_retention\_count](#input\_backup\_retention\_count) | Cuántos respaldos diarios se conservan. CLAUDE.md §3.6 pide 30 días. | `number` | `30` | no |
| <a name="input_database_version"></a> [database\_version](#input\_database\_version) | Versión de PostgreSQL. | `string` | `"POSTGRES_18"` | no |
| <a name="input_databases"></a> [databases](#input\_databases) | Bases de datos que se crean en la instancia. | `list(string)` | <pre>[<br/>  "app"<br/>]</pre> | no |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Impide borrar la instancia. true en prod; false en dev para poder apagar el sandbox. | `bool` | `true` | no |
| <a name="input_disk_size_gb"></a> [disk\_size\_gb](#input\_disk\_size\_gb) | Tamaño inicial del disco en GB (crece solo). | `number` | `10` | no |
| <a name="input_dr_replica"></a> [dr\_replica](#input\_dr\_replica) | Réplica de lectura en otra región para recuperación ante desastres (prod). null = sin réplica. | <pre>object({<br/>    region  = string<br/>    kms_key = string<br/>    tier    = optional(string)<br/>  })</pre> | `null` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_high_availability"></a> [high\_availability](#input\_high\_availability) | true = instancia REGIONAL con failover automático a otra zona (prod, 99.9 %). false = ZONAL (dev). | `bool` | `false` | no |
| <a name="input_iam_service_accounts"></a> [iam\_service\_accounts](#input\_iam\_service\_accounts) | Cuentas de servicio que entran a la base con autenticación IAM (sin contraseña): alias fijo => email. El alias permite planear aunque el email aún no se conozca. Así no hay contraseñas en el código ni en el estado. | `map(string)` | `{}` | no |
| <a name="input_kms_key"></a> [kms\_key](#input\_kms\_key) | Llave KMS de la instancia principal (salida kms\_keys["<env>-usc1"]["sql"] de 2-security). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_name_suffix"></a> [name\_suffix](#input\_name\_suffix) | Sufijo opcional del nombre de la instancia (bnt-<env>-app-sql-<sufijo>). Vacío = nombre de la convención. | `string` | `""` | no |
| <a name="input_native_backups_enabled"></a> [native\_backups\_enabled](#input\_native\_backups\_enabled) | true = respaldos nativos de Cloud SQL y PITR en la instancia principal. false = los hace Backup and DR (módulo backup-dr); apaga backup\_configuration.enabled y point\_in\_time\_recovery\_enabled. | `bool` | `true` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID de la VPC del entorno (salida network\_id de 3-networks). La instancia solo tendrá IP privada en esta red. | `string` | n/a | yes |
| <a name="input_pitr_log_retention_days"></a> [pitr\_log\_retention\_days](#input\_pitr\_log\_retention\_days) | Días de logs de transacciones para recuperar a cualquier minuto (PITR). Es lo que permite un RPO de minutos. | `number` | `7` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto de la instancia (en sandbox, el mismo de la red). | `string` | n/a | yes |
| <a name="input_psa_connection"></a> [psa\_connection](#input\_psa\_connection) | Nombre del peering de Private Service Access (salida psa\_connection\_peering de 3-networks). Garantiza que la conexión exista antes de crear la instancia. | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región de la instancia principal. | `string` | `"us-central1"` | no |
| <a name="input_tier"></a> [tier](#input\_tier) | Tamaño de la máquina. db-f1-micro para dev (barato, sin HA); db-custom-2-7680 o mayor para prod. | `string` | `"db-f1-micro"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_connection_name"></a> [connection\_name](#output\_connection\_name) | Nombre de conexión (<proyecto>:<región>:<instancia>) que usa el Cloud SQL Auth Proxy. |
| <a name="output_dr_replica_name"></a> [dr\_replica\_name](#output\_dr\_replica\_name) | Nombre de la réplica de DR, o null si no hay. |
| <a name="output_instance_name"></a> [instance\_name](#output\_instance\_name) | Nombre de la instancia principal. |
| <a name="output_native_backups_enabled"></a> [native\_backups\_enabled](#output\_native\_backups\_enabled) | true si la instancia principal usa respaldos nativos; false si los hace Backup and DR. Se lee del recurso, no de la variable. |
| <a name="output_private_ip"></a> [private\_ip](#output\_private\_ip) | IP privada de la instancia principal. |
<!-- END_TF_DOCS -->