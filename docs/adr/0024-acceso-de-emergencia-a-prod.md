# ADR 0024 — Acceso de emergencia a prod (break-glass) en el sandbox

- **Estado:** propuesta por el equipo el 25 de noviembre de 2026, **sin
  respuesta de Banorte** (no se le preguntó). **Nada de este procedimiento se
  ha ensayado** (ver "Lo que no está ensayado").
- **Fecha:** 2026-11-25
- **Procedimiento:** [runbook `acceso-emergencia-prod.md`](../runbooks/acceso-emergencia-prod.md)

## Contexto

`CLAUDE.md` §7 deja como hueco de diseño qué pasa si alguien necesita entrar
a `prod` fuera del pipeline. Este ADR lo resuelve **para el sandbox real**,
no para la landing zone dibujada en §3.

Lo que hay hoy (hechos del repositorio, no supuestos):

| Hecho | Fuente |
|---|---|
| No hay organización de GCP ni grupos `gcp-*`. Es decisión cerrada | ADR 0021 |
| Una persona tiene `owner` sobre el proyecto (excepción ya documentada) | ADR 0022 (controles 1.1 y 1.2), runbook `inventario-activos-2026-11-23.md` |
| prod solo se despliega por el workflow Apply, en dos etapas, con aprobaciones por issue (`trstringer/manual-approval`, 2 por defecto, quien lanza no aprueba, caducan a las 6 h) | ADR 0007, `.github/workflows/apply.yml` |
| El endpoint por IP del clúster de prod tiene 0 redes autorizadas y el endpoint DNS no admite tráfico de fuera de Google Cloud | `modules/gke`, `stages/5-workloads/envs/prod` |
| La variable de repo `PROD_DNS_ENDPOINT` abriría el endpoint DNS de prod por el pipeline. **Está en el PR #107, abierto, apilado sobre el #99 (también abierto): no existe en `main`** | PR #107 |
| Cloud SQL de prod: solo IP privada, `cloudsql.iam_authentication` encendido, `ssl_mode = TRUSTED_CLIENT_CERTIFICATE_REQUIRED`, usuarios IAM solo de cuentas de servicio | `modules/cloud-sql/main.tf` |
| Binary Authorization bloquea en prod las imágenes sin firma | ADR 0011 |
| Config Sync revierte en menos de 20 s los cambios a mano sobre lo gestionado y su webhook rechaza borrarlo | ADR 0014, prueba del 23 nov |
| Logs de auditoría de acceso a datos para `allServices` | `stages/0-bootstrap/audit.tf` |
| prod normalmente está **destruido** en el sandbox; se levanta para mediciones y simulacros | `CLAUDE.md` §2 |

Lo que dice la documentación oficial de Google Cloud y condiciona el diseño
(consultada el 25 nov 2026, URL en "Fuentes"):

1. Las condiciones de IAM **no se pueden usar** con los roles básicos
   heredados `owner`, `editor` y `viewer` [1].
2. Una asignación con condición **no anula** una asignación sin condición del
   mismo principal [1]. Consecuencia: darle a la persona con `owner` un rol
   temporal no le quita ni le pone nada. El acceso temporal con condición solo
   sirve para **otra** persona o cuenta.
3. Privileged Access Manager (PAM) da elevación temporal "justo a tiempo" con
   aprobación opcional, pero **usa solo el agente de servicio de la
   organización** [3]. Sin organización no se puede usar. Esto es una
   **inferencia** de esa frase: la página no dice literalmente "requiere
   organización". PAM tampoco admite `owner`, `editor` ni `viewer` [2].
4. Los logs de auditoría de actividad de administración se escriben siempre y
   no se pueden desactivar [4]. Se espera que ahí queden los cambios de IAM
   y de configuración del clúster; la página no los enumera uno por uno.

## Cuándo es una emergencia

Se usa el acceso de emergencia **solo si se cumplen las tres**:

1. Hay un incidente activo en prod: caída o degradación de una carga crítica
   (objetivo 99.9 %), pérdida o corrupción de datos, o un incidente de
   seguridad (por ejemplo, una credencial expuesta o una carga comprometida).
2. **No se puede resolver con un pull request a tiempo**: el pipeline no
   funciona, GitHub no está disponible, o esperar el ciclo normal (PR, CI,
   merge, dos aprobaciones) pone en riesgo el RTO de 4 h o los datos.
3. Lo que hay que hacer no es destruir prod. Borrar recursos de prod sigue
   siendo solo por el pipeline.

**No** es emergencia: probar algo, depurar sin incidente, "es más rápido a
mano", o un simulacro de DR (los simulacros tienen su propio runbook y son
ensayos planeados).

## Quién decide

Sin organización no hay grupos, así que se decide por **personas con rol en el
equipo**, siguiendo la regla de prod de §3.3 (dos personas):

| Papel | Quién (por rol, `CLAUDE.md` §8) |
|---|---|
| Declara la emergencia | Cualquier integrante, abriendo el issue |
| Autoriza | Dos de: líder de proyecto, ingeniero de seguridad, arquitecto cloud. Uno de los dos debe ser el ingeniero de seguridad o la persona con `owner` |
| Ejecuta | Una persona, distinta de al menos uno de los que autorizan |
| Si solo hay una persona disponible | Puede actuar sola; los demás revisan el issue en menos de 24 h. Queda anotado como excepción en el issue |

La autorización se da **por escrito en el issue de GitHub** (comentario
`autorizo`), igual que las aprobaciones de prod del pipeline (ADR 0007).

## Opciones

| # | Opción | A favor | En contra |
|---|---|---|---|
| A | **La persona con `owner` entra directo** con su cuenta | Existe hoy, no requiere preparar nada, sirve aunque GitHub esté caído | Máximo privilegio. No se puede acotar ni caducar con condiciones [1]. Depende de una sola persona. El control es solo de proceso (issue, logs, revisión) |
| B | **Rol predefinido temporal con condición de tiempo** (`request.time < timestamp(...)`) para la persona que atiende, que no es la de `owner`. Lo otorga la persona con `owner` con `gcloud` | Mínimo privilegio (solo los roles que hacen falta), caduca solo [1], queda en los logs de actividad de administración [4] | Se crea fuera de Terraform (deuda de §6.6, como el ADR 0016). `google_project_iam_member` no es autoritativo: el binding extra **no aparece** en `terraform plan`. La documentación consultada no dice que el binding se borre solo al caducar: se quita explícitamente (runbook, paso 5). No sirve para la persona con `owner` [1] |
| C | **Solo por el pipeline**: el arreglo va en un PR, y para entrar se enciende `PROD_DNS_ENDPOINT` y se corre el Apply | Todo queda en Git y en el workflow; no hay drift | Necesita que el PR #107 (y el #99) estén fusionados y que `TF_ROOTS` incluya `prod` y `workloads-prod` (normalmente no los incluye: sin eso el Apply no toca prod). Pasa por las aprobaciones de prod (hasta 6 h de espera). No sirve si lo que falla es GitHub o el pipeline |
| D | **PAM** con entitlements de duración limitada y aprobadores | Es la herramienta pensada para esto: pide justificación, aprueba otra persona y revoca sola [2] | Usa solo el agente de servicio de la organización [3]: **no aplica en el sandbox**. Queda para cuando haya organización |
| E | **Cuenta de servicio de emergencia** que una persona suplanta (impersonación) | No depende de una persona concreta | Sin grupos, quién puede suplantarla es otra lista de personas con un rol sin condición: no mejora a B. Una cuenta más que vigilar |

## Decisión

Se adopta **C primero, B para entrar, A como último recurso**:

1. **Si el arreglo se puede expresar en código, va por el pipeline (C).** Un PR
   chico con el arreglo; las dos aprobaciones de prod las dan quienes
   autorizaron la emergencia. Para cambios en las cargas de prod, el arreglo
   durable es un digest nuevo en `gitops_package_digest` (ADR 0014): un
   cambio a mano en un objeto gestionado lo revierte Config Sync.
2. **Si hace falta entrar** (diagnóstico con `kubectl`, consultas a Cloud SQL):
   la red se abre con `PROD_DNS_ENDPOINT` y el Apply (cuando exista, PR #107);
   la identidad es un **rol predefinido con condición de tiempo (B)** para la
   persona que atiende, máximo 4 h (el RTO), otorgado por la persona con
   `owner`.
3. **La persona con `owner` entra directo (A) solo si** ella misma es quien
   atiende, o el pipeline o GitHub no están disponibles. Si además hay que
   abrir el endpoint sin pipeline, lo hace con `terraform apply` en local
   sobre `stages/5-workloads/envs/prod`: excepción documentada a "nada se
   aplica a mano en prod", igual que el ADR 0016.

En los tres casos: issue antes de entrar, lista de comandos en el issue, cierre
explícito y reconciliación con Terraform (runbook, pasos 5 y 6).

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| El acceso de la persona con `owner` no se puede acotar | Las condiciones no aplican a `owner` [1] y sin organización no hay a quién más dárselo. Se controla solo con proceso y logs |
| El binding temporal y los usuarios de Cloud SQL quedan fuera de Terraform | `google_project_iam_member` y `google_sql_user` no son autoritativos: el plan dice "No changes" aunque sigan ahí. La reconciliación usa `scripts/inventario-activos.sh` (compara los permisos del proyecto con el estado) y la lista de usuarios de Cloud SQL |
| `PROD_DNS_ENDPOINT` no existe en `main` | PR #107 y #99 abiertos. Mientras no se fusionen, abrir el endpoint de prod es un cambio de código o un apply local |
| Abrir el endpoint también deja entrar a `bnt-common-deploy` | `roles/container.developer` incluye `container.clusters.connect` [5] y en el sandbox se da a nivel de proyecto (deuda anotada en el PR #107) |
| Entrar a Cloud SQL pide piezas que no están en el código | Usuario `CLOUD_IAM_USER`, `roles/cloudsql.instanceUser` y `roles/cloudsql.client`, `GRANT` explícitos (un usuario IAM nuevo no tiene privilegios [6]), un cliente con certificado (Auth Proxy o conector) y un camino a la IP privada. Una imagen del proxy sin firmar la bloquea Binary Authorization en prod |
| Alertas parciales | `6-observability/audit-alerts.tf` alerta si cambia quién tiene `roles/owner` (CIS 2.4), pero no si se agrega otro rol, como el temporal de la opción B. Sus filtros están sin confirmar contra GCP (lo dice el propio archivo). La revisión del acceso es manual (runbook, paso 6) |
| Las aprobaciones de prod caducan a las 6 h y piden 2 personas distintas de quien lanza | En una emergencia de madrugada puede no haber dos personas. El runbook permite actuar con una y revisar después |

## Qué cambia con organización

| Hoy (sandbox) | Con organización |
|---|---|
| Persona con `owner` | Nadie con `owner` permanente. `owner` o `roles/resourcemanager.projectIamAdmin` solo en cuentas de emergencia |
| Rol temporal con `gcloud` y condición de tiempo | PAM: un entitlement por papel (por ejemplo, lectura de GKE y Cloud SQL en prod), con justificación obligatoria, aprobación de otra persona y duración máxima [2]. Crearlos con Terraform en `1-org` o `4-projects` (**sin verificar** que el proveedor tenga un recurso para PAM) |
| Decide quien esté disponible | Grupo dedicado (por ejemplo `gcp-breakglass`, sin miembros permanentes, o solo con las cuentas de emergencia) y aprobadores en `gcp-seguridad-admins` |
| Sin cuentas de emergencia | Propuesta del equipo, **sin fuente oficial consultada**: cuentas de emergencia en Cloud Identity, con su uso vigilado |
| Logs en el proyecto | Sink de organización a un proyecto de logs (`1-org`, ADR 0021) y alerta sobre cambios de IAM en prod |

Lo de esta tabla **no está diseñado en código**: `1-org` y `4-projects` no
modelan PAM ni cuentas de emergencia. Es la dirección propuesta.

## Lo que no está ensayado

Nada de lo anterior se ha corrido contra GCP. En particular:

- Otorgar, usar y quitar un rol con condición de tiempo en el proyecto.
- Que el endpoint DNS de prod se abra y cierre con `PROD_DNS_ENDPOINT` (PR #107
  tampoco lo probó contra GCP) y que una persona conecte por él.
- Entrar a Cloud SQL de prod con un usuario IAM de persona (camino de red,
  certificado, `GRANT`).
- La etiqueta de emergencia de Binary Authorization [7] en el clúster
  Autopilot de prod.
- Que `scripts/inventario-activos.sh` detecte un binding con condición.

## Fuentes

Documentación oficial de Google Cloud, consultada el 25 de noviembre de 2026.
Lo que esas páginas no dicen no se afirma aquí.

1. Overview of IAM Conditions — https://docs.cloud.google.com/iam/docs/conditions-overview ; y Configure temporary access — https://docs.cloud.google.com/iam/docs/configuring-temporary-access
2. Privileged Access Manager overview — https://docs.cloud.google.com/iam/docs/pam-overview
3. Privileged Access Manager permissions and setup — https://docs.cloud.google.com/iam/docs/pam-permissions-and-setup
4. Cloud Audit Logs overview — https://docs.cloud.google.com/logging/docs/audit
5. GKE, network isolation (acceso por el endpoint DNS) — https://docs.cloud.google.com/kubernetes-engine/docs/how-to/latest/network-isolation
6. Cloud SQL para PostgreSQL, IAM database authentication — https://docs.cloud.google.com/sql/docs/postgres/iam-authentication ; y Add and manage IAM users — https://docs.cloud.google.com/sql/docs/postgres/add-manage-iam-users
7. Binary Authorization, using breakglass — https://docs.cloud.google.com/binary-authorization/docs/using-breakglass
