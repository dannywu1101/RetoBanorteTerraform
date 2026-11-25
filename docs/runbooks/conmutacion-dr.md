# Runbook — conmutación a us-east4 (DR)

> Último simulacro: [22 de noviembre de 2026](simulacro-dr-2026-11-22.md) — RPO 4.5 s, promoción en 36 s.

**Cuándo:** us-central1 no está disponible, o en el simulacro de DR al cierre de cada sprint.
**Quién:** `gcp-red-admins` + `gcp-seguridad-admins`.
**Metas:** RPO ≤ 15 min, RTO ≤ 4 h.

> `PROYECTO` = ID del proyecto. Requiere que prod tenga la réplica
> `bnt-prod-app-sql-dr` (5-workloads/prod).

## 1. Declarar el incidente (5 min)

Anota la hora. Confirma en la consola de estado de Google Cloud que la falla es
de la región y no de nuestra configuración.

## 2. Ver cuánto atraso tiene la réplica (2 min)

```bash
gcloud sql instances describe bnt-prod-app-sql-dr --project=PROYECTO --format="value(replicaConfiguration,state)"
```

En Cloud Monitoring, la métrica `cloudsql.googleapis.com/database/replication/replica_lag` da el atraso en segundos: ese es el RPO real.

## 3. Promover la réplica a principal (5–10 min)

**Es irreversible:** la réplica deja de seguir a la principal.

```bash
gcloud sql instances promote-replica bnt-prod-app-sql-dr --project=PROYECTO
```

### 3.1 Respaldar la base promovida (en cuanto termine la promoción)

**Comprobar los respaldos de la base promovida.** La documentación de Cloud SQL
dice que una réplica, al promoverse, queda configurada con respaldos
automáticos ("When promoted, read replicas are automatically configured with
backups", *Manage read replicas*,
https://docs.cloud.google.com/sql/docs/postgres/replication/manage-replicas).
Aun así:

- **No hereda la asociación de Backup and DR** de la principal (si
  `PROD_BACKUP_DR = true`, `stages/5-workloads/envs/prod/backup.tf`): Backup and
  DR no asocia réplicas y la asociación es de la instancia de us-central1.
- **No ve los respaldos de la principal:** "Promoted replicas can't access the
  primary instance's backups" (documentación de Cloud SQL, *About Cloud SQL
  backups*).
- **Sin verificar:** si el PITR queda encendido y con qué retención; los valores
  automáticos no son los de `modules/cloud-sql`.

Correr el `describe` de abajo justo después de promover. Si respaldos o PITR
salen apagados, o con valores distintos de los del módulo, aplicar una de estas
dos opciones:

**A. Respaldos nativos en la nueva principal (rápido, para la emergencia).**
Es un cambio fuera del pipeline: anotarlo como excepción en el reporte y
reflejarlo después en código (paso 6). Los valores son los de
`modules/cloud-sql` (08:00 UTC, 30 respaldos, 7 días de PITR):

```bash
gcloud sql instances patch bnt-prod-app-sql-dr --project=PROYECTO \
  --backup-start-time=08:00 --backup-location=us-east4 \
  --enable-point-in-time-recovery \
  --retained-backups-count=30 --retained-transaction-log-days=7
```

**B. Asociarla a Backup and DR en us-east4 (por PR y pipeline).** Lo que hace
falta, ninguna pieza existe todavía:

1. El plan debe estar en **la misma región que la instancia** (documentación de
   Backup and DR, *Manage enhanced backups*): una llamada nueva al módulo
   `backup-dr` con `region = "us-east4"` e `instance_id = "bnt-prod-app-sql-dr"`
   (la bóveda puede estar en otra región, pero con us-central1 caída conviene
   una en us-east4).
2. En `stages/2-security`, dar al agente de Backup and DR
   `roles/cloudkms.cryptoKeyEncrypterDecrypter` sobre la llave `sql` de
   **prod-use4** (hoy solo la tiene sobre la de prod-usc1; la base promovida usa
   la de us-east4). Sin eso la asociación falla.
3. Asociar puede reiniciar la instancia.

Comprobar que quedó respaldada:

```bash
gcloud sql instances describe bnt-prod-app-sql-dr --project=PROYECTO \
  --format="value(settings.backupConfiguration.enabled,settings.backupConfiguration.pointInTimeRecoveryEnabled)"
```

Con la opción B, además, la asociación debe aparecer en
`gcloud backup-dr backup-plan-associations list --location=us-east4 --project=PROYECTO`.

Nada de esta sección se ha ensayado: ni el simulacro del 22 de noviembre ni la
prueba del módulo `backup-dr` (nunca aplicado contra GCP).

## 4. Apuntar la aplicación a la nueva base

La app usa el Cloud SQL Auth Proxy con el *connection name*. Cambia el
connection name a `PROYECTO:us-east4:bnt-prod-app-sql-dr` en la configuración
de la aplicación y vuelve a desplegarla.

## 5. Levantar la aplicación en us-east4

Pendiente (ADR 0009): la subred de DR necesita rangos de GKE. Mientras tanto la
app sigue en el clúster de us-central1 si la región responde parcialmente.

## 6. Volver a la normalidad

1. Con us-central1 sano, crear una réplica nueva desde la instancia promovida.
2. Actualizar el código de 5-workloads/prod para reflejar la nueva topología (nada a mano: PR y pipeline).
   Incluye los respaldos de la nueva principal (paso 3.1): si se usó la opción A,
   pasarla a código; si prod usa Backup and DR, que la asociación apunte a la
   instancia que ahora es principal.
3. Escribir el reporte del simulacro: RPO y RTO medidos.
