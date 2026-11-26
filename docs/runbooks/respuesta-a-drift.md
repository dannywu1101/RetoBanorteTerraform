# Runbook — responder a un aviso de drift

Qué hacer cuando el workflow **Drift** sale en rojo o abre un issue
`Drift detectado en <raíz>`: cómo leer el resultado, cómo saber qué pasó y
cómo cerrarlo (revertir con Apply o reflejar el cambio en el código).

- **Quién:** la persona de guardia del equipo lee el aviso; decide quien
  aprueba esa etapa (sección "Quién decide").
- **Regla:** el Drift **nunca corrige nada**. Usa la cuenta de solo lectura.
  Toda corrección va por el workflow Apply o por un pull request.

> ⚠️ **La ruta "revertir con Apply" no se ha ensayado nunca de punta a punta.**
> En el historial no hay ningún caso de cambio a mano detectado por el Drift
> (ver "Casos reales"). Los dos avisos de drift que hubo fueron código fusionado
> que la nube todavía no tenía.

## 1. Qué hace el workflow (`.github/workflows/drift.yml`)

| Aspecto | Lo que dice el YAML |
|---|---|
| Cuándo | `cron: "0 13 * * *"` (13:00 UTC, 7:00 en Ciudad de México) y a mano (`workflow_dispatch`) |
| Interruptor | Solo corre si la variable del repo `PIPELINE_ENABLED` es `true` |
| Raíces | Una corrida en paralelo por cada raíz de la variable `TF_ROOTS` (`fail-fast: false`). Hoy: `security`, `observability`, `shared`, `dev`, `workloads-dev` |
| Cuenta | `GCP_PLAN_SA` (la de plan, solo lectura) por Workload Identity, con la acción `.github/actions/terraform-init` |
| Qué corre | `terraform plan -lock=false -detailed-exitcode -no-color` en la carpeta de la raíz |
| Límite | 20 min por raíz |

**Hora real observada:** GitHub retrasa los `schedule`. Las 6 corridas
programadas del historial empezaron entre las **19:52 y las 00:28 UTC** (del
día siguiente), no a las 13:00. No cuentes con el aviso a primera hora.

### Cómo avisa, según el código de salida del plan

| Código | Significa | Qué hace el job |
|---|---|---|
| 0 | Sin cambios | Imprime `Sin drift en <raíz>.` y termina en verde |
| 1 | **Error** (permisos, configuración, API) | Imprime el plan y termina en rojo. **No abre issue** |
| 2 | **Drift**: el plan quiere cambiar algo | Abre el issue `Drift detectado en <raíz>`, o comenta en él si ya hay uno abierto con ese título; imprime el plan y termina en rojo |

Consecuencias:

- **Rojo sin issue = error, no drift.** Hay que arreglar el error, porque
  mientras tanto esa raíz no se está revisando.
- El issue trae solo las líneas `  # <recurso> will be ...` y `Plan:` (hasta 50
  líneas). **El detalle del cambio (qué atributo) solo está en el log** del paso
  "Buscar drift" de la corrida enlazada.
- Un mismo issue acumula avisos de días distintos (comentarios). No se cierra
  solo.
- El texto del issue dice "Alguien la cambió fuera del pipeline". Es la
  hipótesis por defecto, **no un diagnóstico**: en el historial nunca fue eso.

### Lo que el Drift NO ve

- Raíces fuera de `TF_ROOTS`: `0-bootstrap` (nunca está), `1-org` y
  `4-projects` (sin desplegar, ADR 0021), y qa y prod mientras están apagados.
- Recursos creados a mano que **no están en el estado**: `terraform plan` solo
  compara lo que Terraform administra. Para eso está
  `scripts/inventario-activos.sh` (Cloud Asset Inventory,
  `docs/runbooks/inventario-activos-2026-11-23.md`).
- Atributos con `ignore_changes` (sección 3.3).

## 2. Leer el resultado

1. Abre la corrida (desde el issue o desde `gh run list --workflow drift.yml`).
2. Mira **qué paso** falló en el job rojo:

   | Paso que falló | Qué es |
   |---|---|
   | `Run ./.github/actions/terraform-init` | Autenticación (Workload Identity), carpeta de la raíz o `terraform init`. Error de configuración, no drift |
   | `Buscar drift`, sin issue nuevo ni comentario | El plan falló (código 1): lee el `Error:` del log |
   | `Buscar drift`, con issue o comentario | Drift (código 2) |

3. Para drift, en el log de "Buscar drift" busca el bloque del recurso: `~`
   (cambio en sitio), `-/+` (reemplazo), `+` (crear), `-` (borrar) y la línea
   `is tainted, so must be replaced` si aplica.
4. Sin abrir el navegador:

   ```bash
   gh run list --workflow drift.yml --limit 10
   gh run view <corrida> --json jobs --jq '.jobs[] | "\(.name) \(.conclusion)"'
   gh run view <corrida> --log-failed
   ```

   Si `--log-failed` sale vacío, el log del job se puede pedir por la API:
   `gh api repos/<dueño>/<repo>/actions/jobs/<id del job>/logs`. Ojo: los logs
   traen el ID del proyecto; no los pegues completos en un issue ni en un doc.

5. Para reproducir en local con credenciales de solo lectura:

   ```bash
   terraform -chdir=<carpeta de la raíz> init -backend-config="bucket=<bucket de estado>"
   terraform -chdir=<carpeta de la raíz> plan -lock=false
   ```

   La carpeta sale de `.github/actions/terraform-init/action.yml`
   (`security` = `stages/2-security`, `observability` = `stages/6-observability`,
   `shared|dev|qa|prod` = `stages/3-networks/envs/<raíz>`,
   `workloads-<entorno>` = `stages/5-workloads/envs/<entorno>`). Planear
   `2-security` en local pide `USER_PROJECT_OVERRIDE=true
   GOOGLE_BILLING_PROJECT=<proyecto>` (ADR 0012).

## 3. Clasificar el cambio

Antes de corregir, decide en cuál de estos casos estás. El caso decide la
salida.

### 3.1 Código adelantado a la nube (el caso más común en el historial)

El código de `main` tiene algo que la nube todavía no: un PR fusionado cuyo
Apply falló, se saltó (la raíz no estaba en `TF_ROOTS`) o dejó un recurso
`tainted`.

- **Cómo reconocerlo:** el cambio del plan coincide con un commit reciente de
  `main` (`git log -S'<atributo>' -- <archivo>`), o el plan dice `is tainted`.
  Revisa también si el último Apply de esa raíz falló:
  `gh run list --workflow apply.yml --limit 10`.
- **Salida:** volver a correr el Apply (sección 4.1) **después de arreglar lo
  que hizo fallar el Apply**. Un recurso `tainted` se va a destruir y crear de
  nuevo: léelo en el plan.

### 3.2 Alguien cambió algo a mano

El plan quiere devolver un atributo a lo que dice el código y nadie fusionó
nada relacionado.

- **Cómo reconocerlo:** busca en los logs de auditoría de actividad de
  administración quién tocó el recurso (solo lectura):

  ```bash
  gcloud logging read 'log_id("cloudaudit.googleapis.com/activity") AND protoPayload.resourceName:"<nombre del recurso>"' \
    --project=<proyecto> --freshness=7d \
    --format="table(timestamp, protoPayload.authenticationInfo.principalEmail, protoPayload.methodName)"
  ```

  Las acciones del pipeline las hacen las cuentas de servicio de apply, build o
  deploy. Si aparece una persona, revisa también la alerta
  `bnt-audit-uso-owner` (sección 6).
- **Salida:** casi siempre **revertir con Apply** (4.1). Solo si el cambio a
  mano era necesario (p. ej. un arreglo de emergencia, `docs/runbooks/acceso-emergencia-prod.md`),
  **reflejarlo en el código** (4.2). En los dos casos se documenta en el issue
  quién lo hizo y por qué.

### 3.3 Cambio de Google o del proveedor

Google cambió un valor por defecto, la API devuelve el atributo en otra forma,
o una versión nueva del proveedor `hashicorp/google` interpreta distinto.

- **Cómo reconocerlo:** nadie tocó el recurso (los logs de auditoría no
  muestran nada de una persona ni del pipeline), y el cambio es de forma
  (orden, mayúsculas, un valor por defecto nuevo) más que de fondo. Si hubo un
  PR que cambió la versión del proveedor o del lockfile, empieza por ahí.
- **Salida:** **reflejar en el código** (4.2): ajustar el valor o, si la API
  reescribe el campo siempre, `ignore_changes` con un comentario que diga por
  qué (como `dashboard_json` en `stages/6-observability/main.tf`). Nunca
  `ignore_changes` sobre algo de seguridad (IP pública, CMEK, firewall).

### 3.4 Ruido conocido

Diferencias que el repo ya documenta y que no son un cambio real:

| Ruido | Dónde está documentado | Estado |
|---|---|---|
| El attestor de Binary Authorization sale como "update in-place" cuando cambian las APIs de `2-security` | ADR 0012, tabla de deudas: el módulo relee la llave pública durante el apply; el cambio real es nulo | Sigue pasando; aplicarlo no cambia nada |
| `scaling` del servicio de Cloud Run | PR #66: `ignore_changes = [scaling]` en `modules/cloud-run/main.tf` | Suprimido. Si vuelve a salir, se perdió la supresión: es un error del código |
| `dashboard_json` del tablero de observabilidad | ADR 0010: `ignore_changes = [dashboard_json]` y `replace_triggered_by` en `stages/6-observability/main.tf` | Suprimido. Igual: si vuelve, es regresión |
| Una variable `PROD_*` del repo cambiada antes de correr el Apply | ADR 0013: entre el cambio de la variable y el Apply, el plan del CI y el drift muestran la diferencia | Desaparece al correr el Apply |

No hay en el repo ningún caso documentado de ruido con el texto "known after
apply"; si aparece, trátalo como 3.1 a 3.3 hasta entenderlo.

### 3.5 Error, no drift (rojo sin issue)

No hay nada que revertir: falta un permiso o la configuración está mal. Se
arregla por PR (normalmente en `0-bootstrap`, que se aplica en local, o en el
workflow) y se vuelve a correr el Drift a mano.

## 4. Las dos salidas

### 4.1 Revertir: volver a aplicar el código

1. Lee el plan del drift completo en el log y confirma que lo que va a hacer
   Terraform es lo que quieres (sobre todo si dice `-/+` o `-`).
2. Corre el Apply a mano:

   ```bash
   gh workflow run apply.yml --ref main
   ```

   - El Apply aplica **todas** las raíces de `TF_ROOTS`, en orden, no solo la
     del drift. Las que no tienen cambios no hacen nada.
   - Las raíces que no son de prod **aplican sin aprobación**, con el plan que
     calcula en ese momento. Por eso el paso 1.
   - Las etapas de prod (`prod` y `workloads-prod`) piden aprobación en un
     issue: por defecto 2 aprobaciones y quien lanza la corrida no cuenta
     (ADR 0007). Una etapa sin cambios no pide aprobación.
   - Solo corre un Apply a la vez (`concurrency: terraform-apply`).
3. Corre el Drift a mano y confirma `Sin drift en <raíz>`:

   ```bash
   gh workflow run drift.yml --ref main
   ```

4. Cierra el issue con un comentario: qué cambió, cuál fue la causa (3.1 a
   3.5), la corrida del Apply y la del Drift en verde.

### 4.2 Reflejar en el código: pull request

1. Cambia el código para que describa la nube real (o agrega el
   `ignore_changes` justificado de 3.3).
2. Si el valor sale de una variable del repo, cámbiala ahí; si sale de una
   decisión de diseño, escribe o actualiza el ADR.
3. Corre `./scripts/verificar.sh`. Abre el PR: el CI comenta el plan de cada
   raíz de `TF_ROOTS`; **la raíz del drift debe decir "No changes"**. Si dice
   otra cosa, el código todavía no coincide.
4. Al fusionar, el Apply corre si el PR toca sus rutas; con "No changes" no
   hace nada. Corre el Drift a mano y cierra el issue como en 4.1.

### Quién decide

| Raíz | Según el diseño (`CLAUDE.md` §3.2) | Hoy, sin organización |
|---|---|---|
| `security`, `observability` | `gcp-seguridad-admins` | El equipo; los grupos `gcp-*` no existen (ADR 0021) |
| `shared`, `dev`, `qa`, `prod` (red) | `gcp-red-admins` | El equipo |
| `workloads-dev` | `gcp-desarrolladores` | El equipo |
| `workloads-prod` y red de prod | 2 aprobaciones | Las personas de la variable `PROD_APPROVERS`, por el issue de aprobación del Apply |

Revertir algo de prod o reflejarlo en el código pasa por las mismas 2
aprobaciones del Apply. La aprobación de 2 personas distintas **no se ha
probado**: las dos corridas con prod usaron 1 aprobación de quien lanzó la
corrida (`CLAUDE.md` §2).

## 5. Casos reales (historial del workflow Drift)

12 corridas al 25 nov 2026 (`gh run list --workflow drift.yml`): 4 en verde y
8 en rojo. De las 8 rojas, **6 fueron errores y 2 fueron drift**. Ninguna fue
un cambio a mano. Horas en UTC.

| Fecha | Corrida | Tipo | Raíz | Qué pasó |
|---|---|---|---|---|
| 19 nov 17:08 | 44573876188 | Error (init) | `shared`, `dev` | Workload Identity rechazó el token: "rejected by the attribute condition". Se corrigió la condición con *immutable subject* (ADR 0006, PR #4) |
| 19 nov 17:11 | 44574426570 | Error (plan) | `dev` | 403 al listar en `servicenetworking.googleapis.com`. Se corrigió con el rol propio de lectura para PSA (ADR 0006, PR #4) |
| 19 nov 17:13 | 44574900317 | Verde | `shared`, `dev` | Primer drift en verde |
| 20 nov 20:51, 21 nov 19:52, 22 nov 20:02 | 44815083710, 44943269837, 45064170085 | Error (init) | `security`, `workloads-dev` | `chdir stages/3-networks/envs/security: no such file or directory` (y lo mismo con `workloads-dev`). `TF_ROOTS` ya tenía esas raíces, pero `main` seguía en `9c6039a` (PR #4), cuya acción `terraform-init` no sabía traducirlas a su carpeta. Se resolvió al fusionar el PR #6 el 22 nov |
| 22 nov 22:13 | 45076483743 | **Drift** (issue #7) | `workloads-dev` | `module.sql.google_sql_database_instance.primary` en sitio: el plan agregaba el flag `log_duration = on`. El código lo tenía desde el commit `0cb2cf4` (19 nov, CKV2_GCP_13) y la instancia no. Caso 3.1; la causa exacta de que no se aplicara no quedó registrada. El comentario de cierre del issue dice que se resolvió en los PR posteriores |
| 23 nov 22:31 | 45280572272 | Error (plan) | `workloads-dev` | `Error 403: Permission 'redis.instances.getAuthString' denied` con Redis encendido (ADR 0017). Caso 3.5 |
| 23 nov 23:13 | 45286837241 | Verde | 5 raíces | Redis ya apagado |
| 24 nov 00:28 | 45297412842 | **Drift** (comentario en el issue #7) | `workloads-dev` | `module.run[0].google_cloud_run_v2_service.this is tainted, so must be replaced` y su permiso de invocación por crear. El Apply que creaba Cloud Run había fallado porque Binary Authorization rechazó la imagen; Terraform lo dejó `tainted`. Caso 3.1. Corregido con los PR #63 y #64; apagado con el #67 |
| 24 nov 22:51 | 45504727420 | Verde | 5 raíces | |
| 25 nov 22:03 | 45709857498 | Verde | 5 raíces | |

El issue #7 se cerró el 24 nov a las 19:07 con la explicación de los dos
avisos y un `terraform plan` de solo lectura en "No changes" en las 5 raíces.
Es el modelo a seguir para cerrar un issue de drift.

Lecciones del historial:

- Cambiar `TF_ROOTS` antes de que `main` tenga el código de esas raíces deja
  el Drift en rojo cada día (3 corridas seguidas, 20 a 22 nov).
- Encender un recurso que la cuenta de plan no puede leer rompe el Drift de
  toda la raíz (Redis). El rol propio `bntTerraformPlanRedisAuth` ya está en
  código (`stages/0-bootstrap/redis-auth.tf`), **sin aplicar** y sin comprobar
  que arregle el plan (ADR 0017).
- Un Apply fallido se ve al día siguiente como drift. Revisar el Apply rojo el
  mismo día evita el aviso.

## 6. Qué queda registrado

| Registro | Qué guarda | Fuente |
|---|---|---|
| Corrida del Drift | Plan completo en el log, por raíz | GitHub Actions (los logs caducan según la retención del repo) |
| Issue `Drift detectado en <raíz>` | Recursos afectados y resumen del plan; un comentario por aviso; la explicación al cerrarlo | GitHub Issues |
| Corrida del Apply | Plan y apply de la corrección; issues de aprobación de prod | GitHub Actions e Issues |
| Pull request (salida 4.2) | El cambio de código, el plan comentado por el CI y la revisión | GitHub |
| Logs de auditoría de actividad de administración | Quién cambió qué recurso y cuándo (Google los registra siempre) | Cloud Audit Logs |
| Logs de auditoría de lectura y de datos | `ADMIN_READ`, `DATA_READ` y `DATA_WRITE` de todos los servicios, incluidas las lecturas del estado de Terraform | `stages/0-bootstrap/audit.tf` (`allServices`, sin miembros exentos) |
| Alerta `bnt-audit-uso-owner` | Avisa cuando una **persona** (no una cuenta de servicio) hace una acción de administración | `stages/6-observability/owner-alert.tf`, ADR 0025 |

Sobre la alerta `bnt-audit-uso-owner`:

- La creó el workflow Apply el 25 nov 2026 a las 23:05 UTC (corrida
  45718546301, merge del PR #119; "1 added" en `observability`).
- Solo mira el log de actividad de administración y solo principales con `@`
  que no sean `gserviceaccount.com`: un cambio a mano hecho con una cuenta de
  servicio **no** la dispara.
- El filtro **no se ha confirmado con un evento real** (las pruebas usan
  proveedor simulado) y la API la limita a 20 alertas nuevas por día.
- Avisa a los canales de correo de `6-observability` (`google_monitoring_notification_channel.email`).

Ante un cambio a mano (3.2), la alerta y el log de auditoría son la evidencia
de quién fue; el issue de drift es la evidencia de qué cambió.

## Resumen de lo no ensayado

| Paso | Estado |
|---|---|
| Revertir un cambio a mano con el Apply (4.1) | Nunca pasó; sin caso real |
| Reflejar un cambio de Google o del proveedor en el código (3.3 y 4.2) | Sin caso real |
| Diagnosticar con `gcloud logging read` (3.2) | Consulta escrita para este runbook, no ejecutada |
| Disparo real de `bnt-audit-uso-owner` | Sin evento real |
| Drift sobre qa y prod | Solo cuando están en `TF_ROOTS`; en el historial ninguna corrida del Drift tiene jobs de `prod` ni de `workloads-prod` |
| Aprobación de prod con 2 personas distintas | Nunca probado |
