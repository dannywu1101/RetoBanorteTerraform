# Runbook — aplicar `1-org` y `4-projects` cuando haya organización

> **ESTE PROCEDIMIENTO NUNCA SE HA EJECUTADO.**
> Está escrito leyendo el código, no ensayado. No hay organización de GCP
> (ADR 0021). Cada comando es "lo que habría que correr", no "lo que funcionó".
> Ninguna salida, tiempo ni cifra de aquí se ha visto en GCP. Espera que algo
> falle en el primer intento y anótalo en este archivo.

**Cuándo:** el día que el equipo tenga una organización de GCP. Hoy no aplica.

> **Organización de prueba nueva (2 dic 2026): lee primero la sección 0.**
> Resume el orden decidido en el ADR 0028. Las secciones 1 a 10 siguen
> valiendo para el detalle de cada raíz.
**Quién:** una persona con permisos sobre la organización (ver 1.4). No el pipeline.
**Duración:** desconocida. Nunca se ha medido.

## Para qué sirve

Crea lo que el sandbox de un solo proyecto no puede tener:

| Raíz | Qué crea (según el código) |
|---|---|
| `stages/1-org` | 5 carpetas, 4 grupos `gcp-*` (opcional), permisos por grupo, 7 políticas de organización, el proyecto `bnt-common-logs-01` con su llave y su bucket, un sink de logs de toda la organización y la auditoría de acceso a datos |
| `stages/4-projects` | 3 proyectos de servicio (`bnt-dev-app-01`, `bnt-qa-app-01`, `bnt-prod-app-01`), sus APIs, el adjunto opcional a la Shared VPC y el perímetro de VPC Service Controls de prod |

Cómo leer este documento:

- **"En el código"** = lo comprobé leyendo los `.tf` y los README.
- **"Supuesto"** o **"sin confirmar"** = nadie lo ha visto correr contra GCP.

> En los comandos, `BUCKET` es la salida `state_bucket` de `0-bootstrap`.
> Todos se corren desde `gcp-datacenter/`.

---

## 0. Organización de prueba nueva desde cero (ADR 0028)

**Nunca ejecutado.** Orden para una organización **nueva y vacía**; el sandbox
no se toca ni se migra. Todo en local, con credenciales de usuario del
superadministrador del dominio nuevo, desde un **clon limpio** del
repositorio (el `backend.tf` de `0-bootstrap` apunta al bucket del sandbox).

Antes del cronómetro (sin medir):

1. Organización creada; roles de la persona que aplica (ADR 0028, punto 7);
   Billing Account User en la cuenta de facturación.
2. Los cuatro grupos `gcp-*` creados en la consola de administración, con
   cuentas del dominio (`manage_groups = false`). `iam.tf` da permisos a los
   cuatro: si falta uno, el apply de `1-org` falla.
3. `compute.skipDefaultNetworkCreation` forzada en la organización con
   `gcloud`, **antes** de crear el proyecto semilla.
4. Proyecto semilla creado con `gcloud` en la raíz de la organización, con
   facturación y APIs base.
5. Políticas que ya trae la organización:
   `gcloud org-policies list --organization=ORG_ID`. Las que coincidan con las
   7 de `1-org` van a `existing_org_policies` (se importan; si no, 409).

Con cronómetro:

| Paso | Raíz | Notas |
|---|---|---|
| 1 | `0-bootstrap` | Estado local con un `backend_override.tf` (`backend "local" {}`, ignorado por git); `state_admin_groups` y `kms_admin_groups` vacíos. Después: borrar el override e `init -migrate-state -backend-config="bucket=$BUCKET"` |
| 2 | `1-org` | `manage_groups = false`, `existing_org_policies`, y `USER_PROJECT_OVERRIDE=true GOOGLE_BILLING_PROJECT=<semilla>` |
| 3 | `4-projects` | `attach_shared_vpc = false` en los tres; `vpc_sc_dry_run = true`; mismo proyecto de cuota |
| 4 | `2-security` | `project_id` = semilla |
| 5 | `3-networks/shared` y `3-networks/dev` | `mode = "sandbox"`, `hub_project_id` = semilla |
| 6 | `6-observability` | `project_id` = semilla |
| 7 | `5-workloads/dev` | |

Después: `terraform plan -detailed-exitcode` en cada raíz; salida 0 = sin
cambios. Las etapas 2, 3, 5 y 6 quedan en el proyecto semilla, no en los
proyectos de `4-projects` (desviación del ADR 0028).

Si una creación falla por ubicación, agrega `gcp.resourceLocations` a
`org_policies_excluded` y vuelve a aplicar `1-org`. Si hay que apagar todas
las políticas: `org_policies_enabled = false`.

---

## 1. Requisitos previos (hoy no existe ninguno)

### 1.1 Organización de GCP

Con Cloud Identity o Workspace. Es la decisión pendiente 2 y 3 de `CLAUDE.md`.
Sin ella no hay carpetas, ni políticas, ni perímetro.

### 1.2 Cuenta de facturación

Con permiso para asociarle proyectos. `stages/4-projects/README.md` nombra
`roles/billing.user` sobre la cuenta. **Sin confirmar.** Ningún `.tf` da ese rol.

### 1.3 Dominio de los grupos

Los cuatro grupos son `<grupo>@<groups_domain>`. Dos caminos, en el código:

- `manage_groups = true` (valor por defecto): Terraform crea los grupos y sus
  integrantes. Necesita la API de Cloud Identity y un rol de administrador de
  grupos. **Sin confirmar** cuál.
- `manage_groups = false`: los administra Banorte. Terraform solo los
  referencia por correo. Los grupos **deben existir antes** del apply; si no,
  los permisos fallarán (supuesto: así se comporta IAM con un grupo inexistente).

### 1.4 Quién hace el primer apply y con qué roles

**Sin confirmar.** El código no lo fija. Lo que sí dicen los README:

- Lo hace una persona de `gcp-org-admins`, en local, con permisos dados **a
  mano una sola vez** sobre la organización.
- Necesita poder: administrar carpetas y proyectos, políticas de organización,
  IAM de la organización, sinks de logs, grupos de Cloud Identity y usar la
  cuenta de facturación.
- Para `4-projects`, el README nombra además: `roles/resourcemanager.projectCreator`
  en las carpetas, `roles/compute.xpnAdmin` (Shared VPC) y
  `roles/accesscontextmanager.policyAdmin` en la organización.

Esos permisos manuales son una excepción a "nada a mano". **Falta el ADR que
los registre** (deuda anotada en el ADR 0021 y en el punto 8.5 de la propuesta).
Escríbelo antes de dar el primer permiso.

Ojo con un hueco del código: `1-org` da `projectCreator` a `gcp-org-admins`
**solo en la carpeta `bootstrap`**. El proyecto de logs va en `common` y los de
servicio en `dev`, `qa` y `prod`. Ningún grupo modelado puede crearlos ahí.

### 1.5 Bucket de estado de `0-bootstrap`

Los dos `backend.tf` usan `backend "gcs"` con prefijos `1-org` y `4-projects`.
El bucket es el de `0-bootstrap`. Hoy ese bucket vive en el proyecto sandbox,
**fuera de toda organización**. Ver la sección 3 antes de usarlo.

`4-projects` lee además, de ese bucket, las salidas `plan_service_account` y
`apply_service_account` de `0-bootstrap` (siempre, aunque el perímetro esté apagado).

### 1.6 Herramientas y credenciales

```bash
gcloud auth application-default login
```

Sin llaves JSON (regla 2). Posible requisito extra, **sin confirmar** para
estas raíces: las APIs de organización y de Cloud Identity, con credenciales
de usuario, suelen pedir un proyecto de cuota:

```bash
export USER_PROJECT_OVERRIDE=true GOOGLE_BILLING_PROJECT=PROYECTO_DE_CUOTA
```

Ya pasa hoy al planear `2-security` en local. Si el plan falla por cuota,
prueba con eso.

---

## 2. Variables que hay que llenar

Cada raíz trae `terraform.tfvars.example`. `terraform.tfvars` no se versiona.
Aquí van solo los nombres: **no escribas valores reales en este repositorio**.

### 2.1 `stages/1-org`

Sin valor por defecto (el plan no arranca sin ellas):

| Variable | Qué es | De quién depende |
|---|---|---|
| `org_id` | ID numérico de la organización, sin `organizations/` | Banorte (pendiente 3) |
| `billing_account` | Cuenta de facturación del proyecto de logs, formato `XXXXXX-XXXXXX-XXXXXX` | Banorte (pendiente 3) |
| `groups_domain` | Dominio de los grupos `gcp-*` | Banorte (pendiente 4) |
| `group_members` | Integrantes por grupo. `{}` si `manage_groups = false` | Banorte (pendiente 4) |
| `cost_center` | Etiqueta `cost_center` | equipo |
| `state_bucket` | Salida `state_bucket` de `0-bootstrap` | `0-bootstrap` |

Con valor por defecto:

| Variable | Defecto | Cuándo cambiarla |
|---|---|---|
| `manage_groups` | `true` | `false` si Banorte administra los grupos |
| `pipeline_org_roles` | `[]` | Roles de organización para la cuenta de apply. **Qué roles: sin decidir.** Vacío = el pipeline no recibe nada |
| `log_retention_days` | `30` | Días antes de borrar los logs del bucket |
| `app`, `owner` | `org`, `gcp-org-admins` | Etiquetas |

### 2.2 `stages/4-projects`

Sin valor por defecto:

| Variable | Qué es | De quién depende |
|---|---|---|
| `state_bucket` | Salida `state_bucket` de `0-bootstrap` | `0-bootstrap` |
| `billing_account` | Cuenta de facturación de los tres proyectos | Banorte (pendiente 3) |
| `cost_center` | Etiqueta `cost_center` | equipo |

Con valor por defecto:

| Variable | Defecto | Cuándo cambiarla |
|---|---|---|
| `projects` | `dev`, `qa` y `prod`, todos con `attach_shared_vpc = true` | Ver sección 3: en el primer apply casi seguro hay que poner `attach_shared_vpc = false`. También `sequence` o `function` si un ID está tomado |
| `apis` | 21 APIs (unión de `0-bootstrap` y `2-security`) | Si `5-workloads` necesita otras |
| `vpc_sc_enabled` | `true` | `false` = sin perímetro |
| `vpc_sc_dry_run` | `true` | `false` = el perímetro bloquea. Ver sección 7 |
| `access_policy_id` | `null` | Si la organización **ya tiene** una política de acceso, pon su ID numérico. Solo puede haber una por organización |

---

## 3. Orden de aplicación y lo que no está resuelto

**Lee esta sección completa antes de correr nada. Tiene tres problemas sin diseñar.**

### 3.1 Orden que pide el código

| Paso | Raíz | Por qué va ahí |
|---|---|---|
| 1 | `0-bootstrap` | Crea el bucket de estado y las cuentas del pipeline |
| 2 | `1-org` | Usa ese bucket como backend. Publica `folder_ids` y `org_id` |
| 3 | `3-networks` (modo `landing_zone`) | Solo si se va a adjuntar la Shared VPC |
| 4 | `4-projects` | Lee `1-org`, `0-bootstrap` y, si adjunta, `3-networks/<entorno>` |

### 3.2 Problema 1: orden circular entre `3-networks` y `4-projects`

Punto 8.2 de la propuesta y desviación 2 del ADR 0021. **Sin resolver.**

- `3-networks` va antes que `4-projects`.
- Pero la red necesita proyectos donde vivir, y **nadie crea los proyectos
  host**. `3-networks` no crea proyectos (ADR 0004): recibe el ID por variable.
  `4-projects` solo crea los de servicio.
- `4-projects` lee `project_id` del estado `3-networks/<entorno>`. Con los
  valores por defecto lo lee para dev, qa y prod. Si ese estado no existe o
  no tiene salidas, el plan falla (supuesto; no se ha visto).
- El adjunto exige que el host tenga Shared VPC habilitada. Eso solo pasa con
  `mode = "landing_zone"` en `3-networks`. `4-projects` no lo comprueba.

Las dos salidas que da `stages/4-projects/README.md`:

1. **Aplicar primero sin adjuntar.** En `terraform.tfvars`, `attach_shared_vpc = false`
   en los tres proyectos. Así no se lee `3-networks`. Encenderlo después, por PR.
2. **Crear antes los proyectos host.** No hay código que lo haga. Hacerlo a
   mano viola la regla 6.

Este runbook sigue la salida 1. No es una decisión del equipo: es la única
que el código permite hoy sin crear nada a mano.

### 3.3 Problema 2: `0-bootstrap` y la carpeta `bootstrap`

Segundo círculo, no listado en el ADR 0021:

- `0-bootstrap` va antes que `1-org` (crea el bucket del backend).
- La carpeta `bootstrap`, donde debería vivir el proyecto semilla, la crea `1-org`.
- `0-bootstrap` no crea el proyecto semilla: recibe `project_id`. El ADR 0006
  dice que en landing zone "debería crearse aquí mismo". Ese código no existe.

Consecuencia: el proyecto semilla nace fuera de la carpeta `bootstrap` y
alguien tendría que moverlo después. Mover un proyecto de carpeta no está en
ningún `.tf` ni en ningún runbook.

### 3.4 Problema 3: la migración del sandbox a la organización NO está diseñada

Dicho sin adornos: **no hay plan para pasar de lo que existe hoy a la
jerarquía de carpetas.** Lo que se sabe:

- Todo lo desplegado (`0-bootstrap`, `2-security`, `3-networks`, `5-workloads`,
  `6-observability`) vive en **un** proyecto suelto, sin organización.
- `stages/1-org/README.md` dice que habría que "rehacer `0-bootstrap` o mover
  ese proyecto a la carpeta `bootstrap`". No dice cómo.
- Pasar `3-networks` de `sandbox` a `landing_zone` **recrea las VPC**: cambian
  de proyecto (ADR 0004). No es una migración en caliente.
- Las llaves de KMS de `2-security` y de `0-bootstrap` no se pueden borrar ni
  mover de proyecto. Rehacerlas en otro proyecto es crear llaves nuevas.
- `5-workloads` despliega hoy en el proyecto de la red. **No consume**
  `project_ids` de `4-projects`. Nadie ha escrito ese cambio.
- Meter el proyecto sandbox a una organización con las 7 políticas activas
  puede chocar con lo que ya existe (`stages/1-org/README.md`, sin confirmar).

Lo honesto: este runbook sirve para una organización **nueva y vacía**. Para
migrar el sandbox hace falta primero un diseño y un ADR. No lo improvises aquí.

---

## 4. Aplicar `1-org`

### 4.1 Preparar

1. Confirma que tienes los requisitos de la sección 1.
2. Guarda el bucket:

```bash
BUCKET=$(terraform -chdir=stages/0-bootstrap output -raw state_bucket); echo "$BUCKET"
```

3. Copia el ejemplo y llena los TODO (sección 2.1):

```bash
cp stages/1-org/terraform.tfvars.example stages/1-org/terraform.tfvars
```

4. Decide `manage_groups` (sección 1.3).
5. Lee la sección 6 **antes** del plan: las políticas salen forzadas.

### 4.2 `init`

```bash
terraform -chdir=stages/1-org init -backend-config="bucket=$BUCKET"
```

### 4.3 `plan`

```bash
terraform -chdir=stages/1-org plan
```

Qué revisar en el plan, contra el código:

| Qué | Qué debe verse |
|---|---|
| Carpetas | 5 `google_folder`: `bnt-bootstrap`, `bnt-common`, `bnt-dev`, `bnt-qa`, `bnt-prod`, con padre `organizations/<org_id>` |
| Grupos | 4 `google_cloud_identity_group` y una membresía por integrante. Ninguno si `manage_groups = false` |
| Permisos | Solo `google_folder_iam_member` y `google_organization_iam_member`. **Todos los miembros empiezan con `group:`** (o `serviceAccount:` si llenaste `pipeline_org_roles`). Ningún `user:` |
| Políticas | 7 `google_org_policy_policy` en la raíz. Revisa si llevan `spec` (forzada) o `dry_run_spec` (sección 6) |
| Proyecto de logs | `bnt-common-logs-01` en la carpeta `common`, con `auto_create_network = false` y `deletion_policy = "PREVENT"` |
| Llave | Keyring `bnt-common-logs-usc1-kr`, llave `logs`, en `us-central1`. **Es permanente** (sección 10) |
| Bucket | `bnt-common-logs-<número del proyecto>`, con la llave propia. El nombre no se conoce hasta el apply |
| Sink | `bnt-common-org-sink`, `include_children = true`, con filtro (auditoría, firewall, flow logs, GKE) |
| Auditoría | `google_organization_iam_audit_config` con `allServices` y los tres tipos de log |
| Nada más | Ninguna destrucción ni reemplazo: es un primer apply |

Si el plan falla por un nombre de constraint, de rol o de API: es lo esperado
la primera vez (sección 9). Corrige el nombre en el código por PR. No lo
arregles a mano en la consola.

### 4.4 `apply`

```bash
terraform -chdir=stages/1-org apply
```

Si falla a medias, **no destruyas**. Lee el error, corrige y vuelve a correr
el mismo `apply`: retoma donde se quedó. Fallos que el código hace probables
(ninguno visto):

- **Permiso sobre la llave al crear el bucket.** El permiso del agente de
  Storage se acaba de crear. Ya pasó en `0-bootstrap`: esperar 1 a 2 minutos y
  repetir.
- **El agente de Storage del proyecto de logs.** Se lee con un `data` que
  espera al proyecto. No se ha visto correr.
- **`gcp.resourceLocations` contra el bucket `_Default`** del proyecto de logs
  (sección 6.3). Las políticas y el proyecto se crean en el mismo apply y el
  código no fija cuál va primero.
- **El ID `bnt-common-logs-01` ya está tomado.** La raíz no expone `sequence`
  para este proyecto: habría que cambiar `logs.tf` por PR.

### 4.5 Comprobar

No hay salidas esperadas que copiar: nunca se ha corrido. Qué mirar:

1. Las salidas existen y tienen forma razonable:

```bash
terraform -chdir=stages/1-org output
```

   Deben estar `folder_ids` (5 claves, forma `folders/<n>`), `group_emails`,
   `logs_project_id`, `logs_bucket`, `org_policy_names` y `org_id`.

2. Un segundo plan no propone cambios:

```bash
terraform -chdir=stages/1-org plan
```

3. El estado quedó en el bucket, bajo el prefijo `1-org/`:

```bash
gcloud storage ls "gs://$BUCKET/1-org/"
```

4. En la consola o con `gcloud` (sin comandos escritos aquí porque no se han
   probado): que las carpetas cuelguen de la organización, que las políticas
   aparezcan en la raíz, y que al bucket de logs empiecen a llegar objetos.
   Cuánto tarda el sink en escribir: desconocido.
5. Prueba negativa, si las políticas van forzadas: intentar crear una llave
   de una cuenta de servicio de prueba debe fallar. Hazlo solo en un proyecto
   desechable.

---

## 5. Aplicar `4-projects`

### 5.1 Preparar

1. `1-org` aplicada y con salidas (paso 4.5).
2. Copia el ejemplo y llena los TODO (sección 2.2):

```bash
cp stages/4-projects/terraform.tfvars.example stages/4-projects/terraform.tfvars
```

3. Por la sección 3.2, deja el adjunto apagado en el primer apply. En
   `terraform.tfvars`:

```hcl
projects = {
  dev  = { folder_key = "dev", attach_shared_vpc = false }
  qa   = { folder_key = "qa", attach_shared_vpc = false }
  prod = { folder_key = "prod", attach_shared_vpc = false }
}
```

4. Deja `vpc_sc_dry_run` en `true` (su valor por defecto).
5. Si la organización ya tiene política de acceso, llena `access_policy_id`.
   Si no lo sabes, pregunta antes: crear una segunda falla (supuesto).

### 5.2 `init`

```bash
terraform -chdir=stages/4-projects init -backend-config="bucket=$BUCKET"
```

### 5.3 `plan`

```bash
terraform -chdir=stages/4-projects plan
```

Qué revisar:

| Qué | Qué debe verse |
|---|---|
| Proyectos | 3 `google_project`, cada uno con `folder_id` de **su** carpeta. Compara con `folder_ids` de `1-org` |
| Protección | `deletion_policy = "PREVENT"` y `auto_create_network = false` en los tres |
| Etiquetas | `env` igual al entorno, `app = workloads`, `owner = gcp-desarrolladores`, `cost_center`, `managed_by = terraform` |
| APIs | Las de `var.apis` en cada proyecto |
| Cuenta por defecto | `google_project_default_service_accounts` con `DISABLE` y `REVERT` en cada proyecto |
| Shared VPC | **Ningún** `google_compute_shared_vpc_service_project` (el adjunto está apagado) |
| Perímetro | `bnt_prod_perimeter` con el bloque `spec` y `use_explicit_dry_run_spec = true`. **Si aparece `status`, detente**: iría forzado |
| Contenido | El perímetro lista **solo** el proyecto de prod. Entradas: las cuentas de plan y apply del pipeline |
| Política de acceso | Un `google_access_context_manager_access_policy` solo si `access_policy_id` es `null` |

### 5.4 `apply`

```bash
terraform -chdir=stages/4-projects apply
```

Fallos probables (ninguno visto):

- **ID de proyecto tomado.** Los ID son globales. Cambia `sequence` o
  `function` en `projects` y vuelve a planear.
- **Deshabilitar la cuenta por defecto en el mismo apply que crea el
  proyecto.** Sin confirmar que funcione a la primera. Si falla, repite el apply.
- **Proyecto de cuota para Access Context Manager.** Ver 1.6.
- **Una API que no se deja habilitar** (`anthosconfigmanagement`, `gkehub`).
  Sin confirmar.

### 5.5 Comprobar

1. Salidas:

```bash
terraform -chdir=stages/4-projects output
```

   Deben estar `project_ids`, `project_numbers`, `perimeter_name` y
   `vpc_sc_dry_run`. Este último debe decir `true`.

2. Un segundo plan sin cambios:

```bash
terraform -chdir=stages/4-projects plan
```

3. En la consola: cada proyecto en su carpeta, sin red `default`, y el
   perímetro en modo de prueba con un solo proyecto.

### 5.6 Encender el adjunto a la Shared VPC (después)

Solo cuando `3-networks/<entorno>` exista en modo `landing_zone` y publique
`project_id` en el bucket. Por PR: quita `attach_shared_vpc = false` del
entorno, planea y revisa que aparezca **un** `google_compute_shared_vpc_service_project`
por proyecto, con el host correcto. Nunca se ha hecho.

---

## 6. Políticas de organización: empezar en modo de prueba

### 6.1 Recomendación

Empezar con las 7 políticas en `dry_run` y forzarlas después. Por qué:

- Se aplican en la **raíz**: las heredan todas las carpetas y proyectos.
- Sus nombres salen de memoria y nunca se han validado.
- Si la organización ya tiene recursos, una política forzada puede romper
  operaciones que hoy funcionan.
- En modo de prueba solo se registra lo que se habría bloqueado.

### 6.2 Corrección (2 dic 2026): estas 7 NO admiten modo de prueba

La recomendación de 6.1 no se puede cumplir. Según la
[documentación](https://docs.cloud.google.com/resource-manager/docs/organization-policy/dry-run-policy),
`dry_run_spec` solo se acepta con constraints personalizadas, administradas
(`*.managed.*`) y cuatro heredadas (`gcp.restrictServiceUsage`,
`gcp.restrictEndpointUsage`, `gcp.restrictTLSVersion`,
`gcp.restrictTLSCipherSuites`). Las 7 de `1-org` son heredadas: con
`dry_run_spec` la API devuelve error. `modules/org-policies` ahora lo rechaza
en el plan.

Lo que sí hay en `1-org` (ADR 0028):

- `org_policies_enabled = false`: ninguna política.
- `org_policies_excluded`: deja fuera las que se indiquen.
- `existing_org_policies`: importa las que la organización ya trae.

Ninguna de las 7 bloquea el camino de arranque (Workload Identity Federation
sin llaves, nodos de GKE privados, Cloud SQL privado, buckets sin acceso
público). El riesgo real de quedarse fuera es `iam.allowedPolicyMemberDomains`,
que la organización nueva ya trae forzada y que bloquea cuentas `@gmail.com`.

### 6.3 `gcp.resourceLocations` y los buckets `_Default` de Cloud Logging

Desviación 8 del ADR 0021. **Sin confirmar si choca.**

- La política solo permite `us-central1` y `us-east4`.
- Cada proyecto nuevo trae buckets de logs `_Default` y `_Required`, que son globales.
- Si la política impide crearlos, fallaría la creación de **cualquier**
  proyecto nuevo: `bnt-common-logs-01` y los tres de `4-projects`.

La [documentación](https://docs.cloud.google.com/resource-manager/docs/organization-policy/defining-locations)
dice que la constraint no afecta a los recursos globales (cotejado el 2 dic
2026; no visto en GCP).

Qué hacer: si la creación de un proyecto falla con un error de ubicación,
agrega `gcp.resourceLocations` a `org_policies_excluded` en
`terraform.tfvars` de `1-org` y vuelve a aplicar.

### 6.4 Otras dos a vigilar

`storage.publicAccessPrevention` y `sql.restrictPublicIp` pueden chocar con
recursos que ya existan si se meten proyectos viejos a la organización
(`stages/1-org/README.md`, sin confirmar).

"En prod, dos aprobaciones" **no** es una política de organización. Es un
control del pipeline (ADR 0007). No la busques aquí.

---

## 7. VPC Service Controls

### 7.1 Arranca en modo de prueba

En el código: `vpc_sc_dry_run = true` por defecto. El perímetro se escribe en
`spec` y no bloquea nada. Solo registra lo que bloquearía.

### 7.2 Qué protege y qué no

- **Protege las APIs de Google** del proyecto de prod. Por defecto restringe
  cinco: `sqladmin`, `storage`, `redis`, `file` y `secretmanager`.
- **No filtra el tráfico del balanceador interno**, ni el tráfico entre VMs o
  pods. Eso lo hace el firewall.
- La frase de `CLAUDE.md` "del paso 3 al 5 todo queda dentro del perímetro"
  no es exacta (desviación 7 del ADR 0021).

### 7.3 Qué revisar antes de pasarlo a forzado

Pasar a `vpc_sc_dry_run = false` es una **decisión aparte**, por PR, con
aprobación. Antes:

1. Deja el modo de prueba encendido con prod en uso real. Cuánto tiempo: sin
   decidir.
2. Revisa los registros de violaciones del modo de prueba. Dónde aparecen y
   con qué filtro: **sin confirmar**; nunca se han visto.
3. Contesta con esos registros, una por una:
   - ¿Las cuentas de plan y apply del pipeline entran? Viven fuera del
     perímetro. La regla de entrada usa comodines `*` **sin confirmar**.
   - ¿Qué otras identidades llaman a esas APIs desde fuera? El perímetro solo
     deja entrar a plan y apply. **No** están las cuentas de build ni de
     despliegue, ni ninguna persona.
   - ¿El proyecto de prod lee o escribe buckets de **otro** proyecto
     (estado de Terraform, logs, paquetes)? `storage` está restringido.
   - ¿Config Sync, GKE y Cloud SQL siguen funcionando?
4. Confirma el valor `RESTRICTED-SERVICES` y los nombres de los cinco
   servicios. Salen de memoria.
5. Ten listo el regreso: volver a `vpc_sc_dry_run = true` es otro apply. Si
   el perímetro forzado bloquea a la propia cuenta de apply, ese apply puede
   no pasar. **No hay procedimiento de emergencia escrito** (hueco de
   break-glass, sección 7 de `CLAUDE.md`).

No lo fuerces el mismo día que lo creas.

---

## 8. Meter las dos raíces al pipeline (PENDIENTE, no hecho)

Hoy ninguna está en `TF_ROOTS` ni en ningún workflow (ADR 0021). Agregar el
nombre a `TF_ROOTS` **no basta**. Trabajo que falta, visto en el código:

| Dónde | Qué falta |
|---|---|
| `.github/actions/terraform-init/action.yml` | El `case` que traduce el nombre de la raíz a su carpeta solo conoce `security`, `observability`, `workloads-*`, `shared`, `dev`, `qa` y `prod`. Faltan dos entradas. Sus nombres: sin decidir |
| `.github/workflows/apply.yml` | Tiene un job por raíz, en orden. Faltan dos jobs y decidir dónde van (`1-org` antes de todo; `4-projects` según se resuelva 3.2) |
| `.github/workflows/ci.yml` y `drift.yml` | Usan la matriz de `TF_ROOTS`. Solo pasan `hub_project_id`, `project_id`, `cost_center`, `state_bucket`, `notification_email` y `sql_name_suffix`. Faltan `org_id`, `billing_account`, `groups_domain` y `group_members` |
| Cuenta de apply | Sin roles de organización. `pipeline_org_roles` existe y está vacía: **la lista de roles no está decidida** |
| Cuenta de plan | El código **no** tiene cómo darle lectura a nivel de organización. `pipeline_org_roles` solo es para la de apply. Sin eso, el plan en PR y el drift fallarían |
| Aprobaciones | Decidir si `1-org` y el perímetro piden las 2 aprobaciones de prod |
| Variables de GitHub | Variables nuevas del repo. `group_members` trae correos de personas: decidir dónde vive |

Mientras no se haga, estas raíces quedan **fuera del drift diario**: nadie
detecta cambios hechos a mano sobre ellas.

El primer apply de `1-org` no puede ser del pipeline de ningún modo: alguien
tiene que darle antes los roles de organización (ADR 0021).

---

## 9. Sin confirmar contra GCP

Todo esto se probó solo con `mock_provider`, que comprueba la forma del plan.
Cada fila hay que comprobarla en el primer plan o apply real.

| # | Qué | Dónde está anotado |
|---|---|---|
| 1 | Nombres de las 7 constraints. **Cotejados en la documentación el 2 dic 2026: existen** | `modules/org-policies`, `stages/1-org` |
| 2 | Nombres de todos los roles de `iam.tf`. **Cotejados el 2 dic 2026: existen** | `stages/1-org/iam.tf` |
| 3 | Que esos roles se puedan dar en carpeta u organización como está escrito | `modules/iam` (lo valida GCP al aplicar) |
| 4 | `gcp.resourceLocations` contra los buckets `_Default` de Cloud Logging | ADR 0021, `stages/1-org` |
| 5 | `storage.publicAccessPrevention` y `sql.restrictPublicIp` contra recursos existentes | `stages/1-org` |
| 6 | Que `dry_run_spec` valga para las 7 constraints. **No vale** (documentación, 6.2) | este runbook (6.2) |
| 7 | Orden de creación del bucket de logs (agente de Storage leído con `data`) | `stages/1-org` |
| 8 | ID `bnt-common-logs-01` disponible | `stages/1-org` |
| 9 | ID `bnt-dev-app-01`, `bnt-qa-app-01` y `bnt-prod-app-01` disponibles | `stages/4-projects`, ADR 0021 |
| 10 | Crear grupos con Terraform: API de Cloud Identity y rol necesario | `stages/1-org` |
| 11 | Lista exacta de roles de quien hace el primer apply | `stages/1-org`, `stages/4-projects` |
| 12 | Proyecto de cuota (`USER_PROJECT_OVERRIDE`, `GOOGLE_BILLING_PROJECT`) para Cloud Identity y Access Context Manager | las dos raíces |
| 13 | Nombres de las 21 APIs en un proyecto nuevo, y que basten para `5-workloads` | `stages/4-projects` |
| 14 | Que `anthosconfigmanagement` y `gkehub` se habiliten sin más requisitos | `stages/4-projects` |
| 15 | Deshabilitar la cuenta por defecto de Compute Engine en el mismo apply que crea el proyecto | `stages/4-projects` |
| 16 | El valor `RESTRICTED-SERVICES` | `modules/vpc-sc` |
| 17 | Nombres de los cinco servicios restringidos | `modules/vpc-sc` |
| 18 | El comodín `*` en las reglas de entrada del perímetro | `modules/vpc-sc` |
| 19 | Que las cuentas del pipeline, fuera del perímetro, puedan aplicar en prod con el perímetro forzado | `stages/4-projects` |
| 20 | Formato de `org_id` que publica `1-org` (se acepta con o sin prefijo) | `stages/4-projects` |
| 21 | `organizationAdmin` permanente para `gcp-org-admins`; quitarlo tras el arranque no está modelado | `stages/1-org` |
| 22 | Volumen y costo de la auditoría de acceso a datos de toda la organización | sin estimar en ningún documento |
| 23 | Hallazgos de Security Command Center (objetivo 4 del reto) | ADR 0021; checkov no lo sustituye |

---

## 10. Cómo deshacer

`terraform destroy` **no** deja la organización como estaba. Varias piezas
están protegidas a propósito y otras no se pueden borrar en GCP.

### 10.1 Lo que se quita con un PR y un apply

| Qué | Cómo, según el código |
|---|---|
| Perímetro de prod | `vpc_sc_enabled = false`. Si el módulo creó la política de acceso, también se borra |
| Perímetro forzado | Volver a `vpc_sc_dry_run = true` (ver el riesgo en 7.3) |
| Adjunto a la Shared VPC | `attach_shared_vpc = false` en ese proyecto |
| Permisos | `modules/iam` es aditivo (`*_iam_member`): quitar una entrada quita solo ese permiso |
| Grupos e integrantes | Quitar el integrante de `group_members`, o `manage_groups = false` (borra los grupos que creó Terraform) |
| Políticas de organización | Quitar la constraint de `policies.tf`. La política vuelve a lo heredado o al valor por defecto de Google |
| Sink y auditoría | Quitar los recursos de `logs.tf`. Los logs ya escritos se quedan en el bucket |
| Cuenta por defecto de Compute Engine | Va con `REVERT`: quitar el recurso la vuelve a habilitar |

Orden si se deshace todo: primero `4-projects`, después `1-org`.

### 10.2 Lo que el código impide borrar (hay que cambiar código primero)

| Qué | Protección | Para quitarla |
|---|---|---|
| Carpetas | `deletion_protection = true` en `modules/folder` | La raíz `1-org` no expone la variable. PR que la pase en `false`, apply, y después destruir |
| Proyectos | `deletion_policy = "PREVENT"` en `modules/project` | Ninguna de las dos raíces expone la variable. PR que la pase como `DELETE` (borra) o `ABANDON` (lo saca del estado y lo deja en GCP), apply, y después destruir |
| Llave de logs | `prevent_destroy` en `modules/kms` | `destroy` falla aquí. Ver 10.3 |
| Bucket de logs | `force_destroy = false` en `modules/storage` | No se borra mientras tenga objetos. La raíz no expone la variable |
| APIs | `disable_on_destroy = false` | Se quedan habilitadas al destruir. Es a propósito |

Quitar un proyecto de `var.projects` **no lo borra**: el plan falla por
`PREVENT`. Es lo esperado.

### 10.3 Lo que no se puede deshacer

- **El keyring `bnt-common-logs-usc1-kr` y la llave `logs`.** En GCP no se
  borran. Solo se pueden desactivar o destruir sus versiones. Un apply nuevo
  con el mismo nombre fallaría porque ya existe (así pasa en `0-bootstrap`,
  ADR 0006).
- **Los ID de proyecto.** Un proyecto borrado queda pendiente de borrado un
  tiempo y su ID no se puede reutilizar. Plazo exacto: sin confirmar. Si
  borras `bnt-prod-app-01`, cuenta con no recuperar ese nombre.
- **Lo que una política forzada ya bloqueó.** Quitarla no repone lo que
  falló mientras estuvo activa.
- **Los logs con retención.** Los ya escritos se borran solos a los
  `log_retention_days`; borrar el bucket antes es perder la auditoría.
- **Los permisos dados a mano** para el primer apply (1.4). No están en
  ningún estado: hay que quitarlos a mano y dejar constancia en el ADR.

---

## Si algo sale mal

- **El plan falla por un nombre** (constraint, rol, API, servicio): esperado.
  Corrige en el código por PR y anota la fila de la sección 9.
- **El apply falla a medias:** no destruyas. Corrige y repite el `apply`.
- **Un segundo plan muestra cambios:** no apliques. Puede ser un valor que
  GCP normaliza distinto de como está escrito. Investiga antes.
- **El perímetro bloquea al pipeline:** ver 7.3. No hay procedimiento de
  emergencia escrito.
- **Dudas sobre el estado:** el bucket tiene versionado
  (`docs/runbooks/migrar-estado.md`, "Si algo sale mal").

Cuando esto se ejecute de verdad, cambia el aviso del principio por la fecha,
quién lo corrió y qué falló. Hasta entonces, este archivo es una hipótesis.
