# ADR 0010 — Observabilidad: logs centralizados, alertas y tablero

- **Estado:** aceptada.
- **Fecha:** 2026-11-22

## Decisión

`stages/6-observability` (aplicada en el sandbox, 9 recursos):

| Pieza | Detalle |
|---|---|
| Logs centralizados | Bucket `bnt-common-logs-<número>` con CMEK (llave nueva `common-usc1/gcs` de 2-security) y retención de 30 días. Un sink con identidad propia envía auditoría, firewall, VPC flow logs y GKE |
| Alertas | CPU de Cloud SQL > 80 %, disco > 85 %, atraso de la réplica > 60 s, reinicios de contenedores en GKE |
| Canal | Correo del equipo (variable `notification_email`), configurado |
| Tablero | `bnt-datacenter` con las mismas 4 métricas |

El JSON del tablero lo reescribe la API; se ignora esa reescritura y el tablero se recrea cuando su definición cambia en el código (`replace_triggered_by`), para no generar drift falso.

## Fuera de alcance

- **Security Command Center:** necesita organización.
- 6-observability ya está en el pipeline (raíz `observability`, después de `security`); las cuentas del pipeline recibieron `logging.configWriter`/`monitoring.editor` (apply) y `logging.viewer`/`monitoring.viewer` (plan). El correo de alertas va en la variable de GitHub `NOTIFICATION_EMAIL`.
