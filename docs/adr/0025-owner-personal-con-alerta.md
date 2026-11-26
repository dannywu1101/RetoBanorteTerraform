# ADR 0025 — El rol `owner` de una persona se queda, con una alerta cada vez que se usa

- **Estado:** aceptada por el equipo el 25 de noviembre de 2026; sin respuesta de Banorte. La alerta está en código (`stages/6-observability/owner-alert.tf`) y **no está aplicada** hasta que se fusione el PR y corra el workflow Apply.
- **Actualización (26 nov 2026):** aplicada por el pipeline (merge del PR #119) y **probada**: mandó correo el 25 nov a las 23:12 UTC por un cambio hecho a mano en dev (escalar `demo`).
- **Fecha:** 2026-11-25

## Contexto

El inventario de Cloud Asset Inventory (23 y 24 de noviembre;
`docs/runbooks/inventario-activos-2026-11-23.md`) encontró, fuera del estado
de Terraform, un permiso de proyecto `roles/owner` otorgado a **una persona**.
Choca con la sección 3.2 de `CLAUDE.md` ("los permisos se otorgan a grupos,
nunca a personas").

No se puede arreglar como dice el diseño:

- Los grupos `gcp-*` necesitan un dominio de Google Workspace o Cloud Identity
  y una organización de GCP. El sandbox no tiene ninguna de las dos
  (pendientes 2 y 4 de la sección 7; ADR 0021).
- Con ese permiso se hacen los pasos que el pipeline no puede hacer:
  `0-bootstrap` (ADR 0006), los applies locales de prod documentados en los
  runbooks y las excepciones a mano (ADR 0016). En los logs de actividad de 30
  días aparece una sola persona haciendo acciones de administración. Quitarle
  el rol sin un grupo que lo reemplace deja el proyecto sin nadie que pueda
  recuperarlo.

## Decisión

1. **El rol `owner` de esa persona se queda como excepción documentada.** No
   se toca su IAM ni se modela en Terraform.
2. **Control compensatorio: una alerta cada vez que se usa.** Una política de
   alerta basada en logs (`google_monitoring_alert_policy` con
   `condition_matched_log`), `bnt-audit-uso-owner`, en `6-observability`, que
   avisa al canal de correo existente (`notification_email`).

Qué vigila el filtro:

```
log_id("cloudaudit.googleapis.com/activity")
AND protoPayload.authenticationInfo.principalEmail:"@"
AND NOT protoPayload.authenticationInfo.principalEmail:"gserviceaccount.com"
[AND protoPayload.authenticationInfo.principalEmail="<owner_principal_email>"]
```

- Solo los logs de **actividad de administración** (Admin Activity): cambios
  de configuración o metadatos. Siempre están encendidos y no se cobran.
- Solo principales con correo que **no** sean cuentas de servicio: el
  pipeline (que entra por Workload Identity Federation con cuentas de
  servicio) y los agentes de Google quedan fuera.
- El `"@"` es necesario: en este proyecto los logs de actividad de GKE vienen
  a nombre de principales internos como `system:serviceaccount:...` y
  `system:gke-...`, que no tienen correo. Sin esa condición la alerta sonaría
  con cada operación interna del clúster (ver "Comprobación con logs reales").
- El correo de la persona **no está en el código**. La variable
  `owner_principal_email` (marcada `sensitive`) es `null` por defecto; `null`
  o `""` = cualquier persona. El pipeline no la pasa hoy, así que en el sandbox
  la alerta vigila a cualquier persona. Como hoy solo hay una persona con
  permisos, el resultado es el mismo.

Se eligió una alerta basada en logs y no una métrica de logs con umbral (lo
que usan las alertas CIS de `audit-alerts.tf`) porque:

- Google recomienda las alertas basadas en logs para eventos "raros e
  importantes", cuando interesa saber que algo pasó y no una tendencia
  (https://docs.cloud.google.com/logging/docs/alerting/monitoring-logs).
- No crea una métrica de usuario: "User-defined logs-based metrics are a class
  of Cloud Monitoring custom metrics and are chargeable"
  (https://cloud.google.com/products/observability/pricing).
- La notificación puede incluir quién lo hizo con un extractor de etiqueta
  (`${log.extracted_label.principal}`), lo que una métrica de conteo no da
  (https://docs.cloud.google.com/logging/docs/alerting/log-based-alerts).

## Límites de la alerta

- **Solo escrituras.** Las lecturas (ver secretos, listar recursos, leer
  datos) van a los logs de Data Access y no entran en el filtro.
- **Suplantación de cuentas de servicio.** Si la persona actúa como una cuenta
  de servicio (`--impersonate-service-account`), el log va a nombre de la
  cuenta de servicio y la alerta no suena. No se cubre.
- **Límites de la API de alertas basadas en logs**
  (https://docs.cloud.google.com/logging/docs/alerting/monitoring-logs): una
  notificación cada 5 minutos como mínimo (es el valor que se usa), 20
  notificaciones y 20 alertas nuevas por día y por política, 2 alertas nuevas
  por minuto. Se extrae solo el principal (cada valor distinto abre su propia
  línea de alertas). En un día de mucho trabajo manual la alerta avisa al
  empezar y luego se satura: es un aviso de "alguien está operando a mano",
  no un registro de cada acción. El registro completo son los logs de
  auditoría.
- **Suena también con lo previsto.** Los applies locales de prod, `0-bootstrap`
  y cualquier `gcloud` de la persona la disparan. Es lo esperado: cada aviso
  se contrasta con un PR, un runbook o una ADR.
- **Sin canal no avisa a nadie.** Si `notification_email` es `null`, la alerta
  existe pero solo se ve en la consola de Cloud Monitoring (igual que las
  demás de esta raíz).

## Comprobación con logs reales (25 de noviembre de 2026, solo lectura)

Se corrió el mismo filtro (sin principal) con `gcloud logging read` sobre los
logs de actividad del sandbox; no se imprimieron correos ni el ID del
proyecto.

| Consulta | Resultado |
|---|---|
| Eventos que casan en 30 días | 1000 o más (tope de la consulta); de una sola persona |
| Eventos por día (19, 22, 23 y 24 nov) | 97, 185, 621 y 229 |
| Borrado a mano de la red `default` (23 nov, ADR 0016) | Casa: 8 eventos `compute.firewalls.delete` y 3 `compute.networks.delete` entre 18:30 y 18:45 UTC |
| Tipo de principal en 3000 eventos de actividad (sin el filtro) | 2910 `system:` de GKE, 89 cuentas de servicio, 1 otro |

Lo que esto **no** prueba: que la política de alerta, una vez creada, abra
la alerta y mande el correo. Eso se ve después del apply, con el primer
evento real.

## Alternativas

| Opción | Por qué no |
|---|---|
| Quitarle `owner` a la persona | Sin organización no hay grupo que lo reemplace; el proyecto queda sin quien pueda recuperarlo y sin quien haga `0-bootstrap` |
| Bajarlo a roles más chicos | Pide definir y probar qué necesita cada paso manual; es trabajo para cuando exista `1-org` con grupos, y no quita el problema de fondo (permiso a una persona) |
| Métrica de logs + alerta con umbral, como en `audit-alerts.tf` | Crea una métrica de usuario que se cobra, cuenta en vez de avisar del evento y la notificación no dice quién fue |
| Dejarlo sin alerta | Un permiso total sin control compensatorio |

## Consecuencias

- `6-observability` crea 1 recurso más (la política de alerta). Ninguno de los
  existentes cambia.
- Costo: hoy 0. Cloud Monitoring empezará a cobrar alertas "no antes del 1 de
  septiembre de 2027" a 0.35 USD al mes por referencia a métrica y 0.50 USD por
  millón de puntos devueltos; "Log-match conditions return no points", así que
  la parte de puntos es 0. La página no dice de forma explícita si una
  condición de log cuenta como referencia a métrica: como mucho, 0.35 USD al
  mes desde esa fecha (https://cloud.google.com/products/observability/pricing).
- Para vigilar solo a la persona (y no a cualquier persona), hace falta una
  variable de repositorio nueva y la línea
  `TF_VAR_owner_principal_email: ${{ vars.OWNER_PRINCIPAL_EMAIL }}` en
  `ci.yml`, `apply.yml` y `drift.yml`. No se agregó.
- Cuando exista `1-org` con grupos, esta excepción se cierra: el rol pasa a
  `gcp-org-admins` (o se quita) y la alerta se mantiene como vigilancia de
  acceso humano.
