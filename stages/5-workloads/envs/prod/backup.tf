# Backup and DR para Cloud SQL de prod (CLAUDE.md §3.6, ADR 0023): respaldo
# diario a una bóveda, 30 días de retención y PITR gobernado por el plan.
#
# Apagado por defecto. El pipeline lo enciende sin tocar código con la variable
# de repo PROD_BACKUP_DR = true (TF_VAR_backup_dr_enabled en apply.yml, ci.yml
# y drift.yml); se apaga borrándola y volviendo a correr el Apply.
#
# Encendido:
#   - Apaga los respaldos nativos y el PITR nativo de la instancia principal
#     (native_backups_enabled = false en main.tf): una instancia no puede usar
#     los dos. Los respaldos nativos que ya existían no los reemplaza la bóveda.
#   - Asocia la PRIMARIA. La réplica de us-east4 no se asocia (Backup and DR no
#     asocia réplicas) y al promoverla no hereda la asociación: ver
#     docs/runbooks/conmutacion-dr.md.
#   - Asociar puede reiniciar la instancia.
#
# Antes de encenderlo (orden):
#   1. 0-bootstrap aplicado con stages/0-bootstrap/backup-dr.tf (rol propio de
#      la cuenta de apply y backupdr.viewer para la de plan). Se aplica en local.
#   2. 2-security aplicado: API backupdr, agente de servicio de Backup and DR y
#      su permiso sobre la llave sql de prod-usc1 (la instancia usa CMEK; sin
#      ese permiso la asociación falla).
#   Si la asociación falla en el mismo apply que apaga los respaldos nativos,
#   prod queda SIN respaldos hasta corregirlo: no se puede encadenar con
#   depends_on entre etapas.
#
# Deuda (ADR 0023, aceptada): la bóveda no se cifra con llave propia porque el
# proveedor google 6.x no tiene encryption_config.

variable "backup_dr_enabled" {
  description = "true = respalda Cloud SQL de prod con Backup and DR (bóveda, plan diario y asociación) y apaga los respaldos nativos de la instancia. false = respaldos nativos de Cloud SQL."
  type        = bool
  default     = false
  nullable    = false
}

locals {
  # Instancia PRINCIPAL (no la réplica de DR).
  backup_dr_instance = module.sql.instance_name

  backup_dr_settings = {
    # 09:00 UTC (03:00 en Ciudad de México): una hora después de la ventana de
    # los respaldos nativos (08:00 UTC) y a la hora del mantenimiento de los
    # domingos (modules/cloud-sql). Propuesta, no decisión de Banorte.
    start_hour     = 9
    retention_days = 30 # CLAUDE.md §3.6
  }
}

module "backup_dr" {
  source = "../../../../modules/backup-dr"
  count  = var.backup_dr_enabled ? 1 : 0

  project_id        = local.project_id
  env               = local.env
  region            = local.region
  instance_id       = local.backup_dr_instance
  backup_start_hour = local.backup_dr_settings.start_hour
  retention_days    = local.backup_dr_settings.retention_days
  labels            = local.labels
}
