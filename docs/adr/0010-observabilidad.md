# ADR 0010 — Observabilidad: logs centralizados, alertas y tablero

- **Estado:** aceptada.
- **Fecha:** 2026-11-22

## Decisión

`stages/6-observability` (aplicada en el sandbox, 9 recursos):

| Pieza | Detalle |
|---|---|
| Logs centralizados | Bucket `bnt-common-logs-<número>` con CMEK (llave nueva `common-usc1/gcs` de 2-security) y retención de 30 días. Un sink con identidad propia envía auditoría, firewall, VPC flow logs y GKE |
| Alertas | CPU de Cloud SQL > 80 %, disco > 85 %, atraso de la réplica > 60 s, reinicios de contenedores en GKE |
| Canal | Correo `notification_email` (`TODO(equipo)`); sin él, las alertas se ven solo en la consola |
| Tablero | `bnt-datacenter` con las mismas 4 métricas |

El JSON del tablero lo reescribe la API; se ignora esa reescritura y el tablero se recrea cuando su definición cambia en el código (`replace_triggered_by`), para no generar drift falso.

## Fuera de alcance

- **Security Command Center:** necesita organización.
- 6-observability aún no está en el pipeline (falta dar roles de Logging y Monitoring a las cuentas del pipeline).
