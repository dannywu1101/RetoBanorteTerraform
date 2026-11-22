# Evidencia — simulacro de DR del 22 de noviembre de 2026

Simulacro de conmutación de Cloud SQL de us-central1 a us-east4, siguiendo
[conmutacion-dr.md](conmutacion-dr.md). Proyecto sandbox; prod se levantó solo
para el simulacro y se destruyó al terminar.

## Resultado

| Meta (CLAUDE.md §1) | Medido | ¿Cumple? |
|---|---|---|
| **RPO ≤ 15 min** | Atraso máximo de la réplica en la hora previa: **4.5 s**; último valor antes de promover: **0 s** | ✅ |
| **RTO ≤ 4 h** (base de datos) | Promoción de la réplica a principal: **36 s** | ✅ |
| Desplegar desde cero < 90 min | Red + cómputo + datos de prod (42 recursos) con Terraform: **15 min** | ✅ (una etapa; la medición del pipeline completo queda pendiente) |

## Línea de tiempo (UTC)

| Hora | Evento |
|---|---|
| 22:17:26 | Inicio de `terraform apply` de `3-networks/prod` |
| 22:19:02 | Red de prod lista (24 recursos) |
| 22:32:34 | `5-workloads/prod` listo (18 recursos): Cloud SQL REGIONAL `bnt-prod-app-sql` y réplica `bnt-prod-app-sql-dr` en us-east4 |
| 22:38:57 | Inicio de `gcloud sql instances promote-replica bnt-prod-app-sql-dr` |
| 22:39:33 | Réplica promovida: `CLOUD_SQL_INSTANCE`, `RUNNABLE`, sin principal, us-east4 |

## Cómo se midió

- **RPO:** métrica `cloudsql.googleapis.com/database/replication/replica_lag` de Cloud Monitoring para `bnt-prod-app-sql-dr` (6 puntos en la última hora). Con replicación asíncrona, el atraso es lo máximo que se perdería si la principal fallara en ese instante. Además, PITR permite volver a cualquier minuto de los últimos 7 días.
- **RTO:** tiempo de reloj de `promote-replica` hasta que la instancia quedó como principal independiente.

## Limitaciones (honestas)

- La base no tenía carga de trabajo real: el atraso con tráfico de producción será mayor. Hay que repetir el simulacro con datos de prueba escribiéndose.
- El RTO medido es solo de la base de datos. Falta levantar la aplicación en us-east4: la subred de DR no tiene rangos de GKE (ADR 0009), así que no se midió el RTO de la app completa.
- No se probó el regreso a us-central1 (paso 6 del runbook).
