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
3. Escribir el reporte del simulacro: RPO y RTO medidos.
