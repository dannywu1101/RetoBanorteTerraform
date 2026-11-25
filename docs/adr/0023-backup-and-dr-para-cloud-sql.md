# ADR 0023 — Backup and DR para Cloud SQL de prod: módulo `backup-dr`, y la bóveda sin llave propia

- **Estado:** propuesta, a la espera de revisión del equipo. El módulo existe con pruebas simuladas; **nunca se ha aplicado contra GCP**. Sin respuesta de Banorte (no se le preguntó).
- **Fecha:** 2026-11-24
- **Número:** este ADR es el 0023 porque el PR #94 (abierto) ya usa el 0022. El índice `docs/adr/README.md` no se toca aquí: se actualiza después de fusionar el #94.

## Contexto

CLAUDE.md, sección 3.6, pide respaldos diarios con Backup and DR y retención de
30 días, además de la réplica de Cloud SQL en us-east4. Hoy la instancia usa los
respaldos nativos de Cloud SQL (`backup_configuration` en `modules/cloud-sql`).

Lo que dice la documentación oficial de Backup and DR para Cloud SQL (revisada el
24 de noviembre de 2026):

- Backup and DR reemplaza los respaldos nativos: una instancia no puede usar los dos.
- El PITR lo gobierna el plan (`log_retention_days`), no la instancia.
- Asociar un plan puede reiniciar la instancia.
- No se puede asociar una réplica, y una réplica promovida no hereda la asociación.
- Es compatible con la réplica entre regiones normal.
- Con CMEK, la restauración entre regiones queda bloqueada mientras la región de la
  bóveda está caída.
- Si la instancia está protegida con CMEK, el agente de servicio de Backup and DR
  necesita `roles/cloudkms.cryptoKeyEncrypterDecrypter` sobre la llave de la
  instancia. El agente vive en el proyecto de la bóveda.
- Solo si la instancia está en otro proyecto que la bóveda hace falta dar
  `roles/backupdr.cloudSqlOperator` a la cuenta de la bóveda en el proyecto de la
  instancia.

Fuentes: `https://docs.cloud.google.com/backup-disaster-recovery/docs/cloud-console/sql/csql-backup`
y los permisos de rol en `https://cloud.google.com/iam/docs/roles-permissions/backupdr`.

## Decisión

1. Se crea `modules/backup-dr` con tres recursos: `google_backup_dr_backup_vault`,
   `google_backup_dr_backup_plan` (Cloud SQL, diario, con PITR) y
   `google_backup_dr_backup_plan_association` a la instancia primaria.
2. `2-security` habilita `backupdr.googleapis.com`.
3. `0-bootstrap` da a la cuenta de apply un rol propio (`bntTerraformBackupDr`)
   y a la de plan `roles/backupdr.viewer`. Ningún rol predefinido cubre apply sin
   dar mucho más (servidores de gestión, políticas de protección automática,
   prueba gratuita): `backupvaultAdmin` no crea planes y `backupUser` no crea
   bóvedas ni planes.
4. La bóveda usa `access_restriction = "WITHIN_PROJECT"`. El valor por defecto
   (`WITHIN_ORGANIZATION`) necesita una organización y el sandbox no la tiene.
5. El módulo no se cablea en `5-workloads/envs/prod` en este PR (lo hace el equipo).

## Deuda: la bóveda no se cifra con llave propia (regla 4)

La regla 4 pide CMEK en todo dato. **Los respaldos de la bóveda quedan cifrados
con la llave por defecto de Google**: el recurso `google_backup_dr_backup_vault`
del proveedor `google` **no tiene** el bloque `encryption_config` en la versión
fijada (6.50.0, la última 6.x) ni en las 7.x hasta 7.10. Solo aparece en la rama
`main` del proveedor, todavía sin versión publicada que lo traiga.

- Sin `encryption_config`, en v6.50.0: `https://raw.githubusercontent.com/hashicorp/terraform-provider-google/v6.50.0/website/docs/r/backup_dr_backup_vault.html.markdown`
- Con `encryption_config` (`kms_key_name`), en `main`: `https://raw.githubusercontent.com/hashicorp/terraform-provider-google/main/website/docs/r/backup_dr_backup_vault.html.markdown`

Por eso el módulo **no** recibe `kms_key`: la variable no haría nada. La API de
Backup and DR sí admite la llave (según el documento de `main`); lo que falta es
el proveedor.

Cierre de la deuda: cuando una versión publicada del proveedor traiga
`encryption_config`, subir el proveedor, crear en `2-security` una llave en la
misma región que la bóveda (una llave KMS no se borra nunca), darle el permiso al
agente de servicio de Backup and DR y agregar `kms_key` al módulo con la
validación por regex del repo. Cambiar la llave de una bóveda existente puede
obligar a recrearla, y no se puede borrar una bóveda con respaldos dentro de su
retención mínima: conviene decidirlo antes del primer apply en prod.

## Lo que falta para que funcione (no está en este PR)

- **Apagar los respaldos nativos** en `modules/cloud-sql/main.tf`, bloque
  `settings.backup_configuration` (hoy `enabled = true`, `start_time`, PITR,
  `transaction_log_retention_days` y `backup_retention_settings`). Recomendación:
  un interruptor `native_backups_enabled` (por defecto `true`) que ponga
  `enabled = false` y `point_in_time_recovery_enabled = false` cuando se use
  Backup and DR; es más claro que `ignore_changes`, que dejaría a la instancia
  con una configuración que el código ya no describe. Ese archivo lo edita otro agente.
- **Permiso sobre la llave de la instancia (CMEK):** en `2-security`, crear el
  agente de servicio de Backup and DR (`google_project_service_identity` con
  `backupdr.googleapis.com`, en `agents.tf`), agregarlo a `local.agents` y a
  `data_keys.sql` en `main.tf` para que reciba
  `roles/cloudkms.cryptoKeyEncrypterDecrypter` en las llaves `sql`. Sin esto, el
  respaldo de una instancia con CMEK fallará. No se incluyó porque el plan de
  `2-security` de este PR debe mostrar solo la API nueva.
- **Runbook de conmutación** (`docs/runbooks/conmutacion-dr.md`): al promover la
  réplica de us-east4, hay que volver a asociarla a un plan.
- **Hora de la ventana** (`backup_start_hour`): sin valor por defecto, decide el equipo.

## Cableado en prod (PR `feat/backup-dr-prod`, sin aplicar)

Lo de la sección anterior, salvo la hora de la ventana que ya se propuso:

- `modules/cloud-sql`: `native_backups_enabled` (por defecto `true`; dev no
  cambia). En `false` apaga `enabled` y `point_in_time_recovery_enabled` de la
  principal. La réplica nunca tuvo bloque de respaldo.
- `stages/2-security`: agente `service-<número>@gcp-sa-backupdr.iam.gserviceaccount.com`
  (`google_project_service_identity`) con `roles/cloudkms.cryptoKeyEncrypterDecrypter`
  **solo** sobre la llave `sql` de prod-usc1. La cuenta de la bóveda no recibe
  nada: la instancia y la bóveda están en el mismo proyecto. La cuenta de apply
  ya tiene `cloudsql.instances.updateBackupDrConfig` por `roles/cloudsql.admin`.
- `stages/5-workloads/envs/prod/backup.tf`: `backup_dr_enabled` (por defecto
  `false`), ventana a las 09:00 UTC y 30 días. El pipeline lo enciende con la
  variable de repo `PROD_BACKUP_DR = true`.
- Runbook de conmutación: paso 3.1 (la base promovida nace sin respaldos).

## Costo (ESTIMADO, sin verificar con la calculadora de Google)

Con las tarifas ya investigadas: almacenamiento 0.000061644 USD por GiB-hora y
administración de Cloud SQL 0.000068493 USD por GiB-hora. Con 730 horas al mes:
unos 0.045 USD por GiB-mes almacenado y 0.050 USD por GiB-mes administrado. No se
sabe cuántos GiB ocupan los respaldos a 30 días ni cómo cobra Google lo
administrado; la instancia de prod usa por defecto un disco de 10 GB.

## Alternativas

| Alternativa | Por qué no |
|---|---|
| Seguir con los respaldos nativos de Cloud SQL | Es lo que hay hoy; no pasa por una bóveda inmutable con retención mínima obligatoria |
| `roles/backupdr.editor` o `admin` para la cuenta de apply | Dan servidores de gestión, políticas de protección automática y prueba gratuita |
| Esperar al proveedor con CMEK | Retrasa el respaldo; el módulo queda listo para agregar `kms_key` después |

## Consecuencias

- Una bóveda con respaldos vigentes no se puede borrar hasta que pase la retención
  mínima: un `terraform destroy` del módulo puede fallar.
- Hasta cerrar la deuda de CMEK, los respaldos de prod no cumplen la regla 4.
- Nada de esto se ha probado contra GCP.
