# Runbook — dar de alta una aplicación nueva

Cómo se agrega una aplicación de negocio a la plataforma: su identidad, su
base de datos, su bucket, sus etiquetas, sus imágenes firmadas y su camino a
prod. Tiene dos partes:

- **Parte A, hoy en el sandbox** (un solo proyecto, sin organización). Es lo
  que el código permite ahora, con los huecos señalados.
- **Parte B, con organización** (`4-projects` y el módulo `project`, ADR 0021).
  **NUNCA SE HA EJECUTADO.**

> ⚠️ **Dar de alta una segunda aplicación no se ha ensayado nunca.** Hoy cada
> entorno tiene **una sola** aplicación cableada a mano (`bnt-<entorno>-app`).
> El código no tiene un mapa de aplicaciones ni un módulo "aplicación": los
> pasos de la parte A dicen qué habría que agregar en un pull request y marcan
> lo que **no existe** todavía.

- **Quién:** el equipo de la aplicación abre el pull request; lo revisa quien
  aprueba la etapa (sección 3.2 de `CLAUDE.md`: `gcp-desarrolladores` en dev,
  2 aprobaciones en prod). Sin organización, los grupos `gcp-*` no existen
  (ADR 0021): en prod aprueban las personas de la variable `PROD_APPROVERS` del
  repo.
- **Nada a mano.** Todo va por pull request y lo aplica el workflow Apply.

## 0. Lo que ya existe y se puede reutilizar

Lo que una aplicación necesita y la plataforma ya da, por entorno
(`stages/5-workloads/envs/<entorno>/main.tf`):

| Pieza | Hoy | Recurso o módulo |
|---|---|---|
| Clúster | GKE Autopilot privado `bnt-<entorno>-app-gke`, uno por entorno | `module.gke` (`modules/gke`) |
| Cuenta de la aplicación | `bnt-<entorno>-app`, sin llaves | `google_service_account.app` |
| Roles de proyecto de la cuenta | `roles/cloudsql.client` y `roles/cloudsql.instanceUser` | `google_project_iam_member.app` |
| Workload Identity | La cuenta de Kubernetes `app/app` actúa como `bnt-<entorno>-app` | `google_service_account_iam_member.app_workload_identity` y `local.app_ksa` |
| Base de datos | Instancia `bnt-<entorno>-app-sql[-sufijo]` (PostgreSQL, IP privada, CMEK, login IAM), base `app` | `module.sql` (`modules/cloud-sql`) |
| Bucket | `bnt-<entorno>-app-data-<número del proyecto>`, CMEK con la llave `gcs` del entorno | `module.data` (`modules/storage`) y `google_storage_bucket_iam_member.app_data` (`roles/storage.objectUser`) |
| Etiquetas | `env`, `app`, `owner`, `cost_center`, `managed_by = terraform`; una sola etiqueta `app` para toda la raíz (`var.app`, por defecto `workloads`) | `local.labels` |
| Imágenes | Repositorio `bnt-common-images` (CMEK, etiquetas inmutables) | `2-security` (ADR 0012) |
| Firma | Attestor y política de Binary Authorization, una por proyecto | `stages/2-security/binauthz.tf` (ADR 0011) |
| Paquete de prod | Repositorio `bnt-common-config`, paquete `prod` | `stages/5-workloads/envs/prod/gitops.tf` (ADR 0014) |

Límites del sandbox que deciden el diseño de la parte A:

- **Cuotas:** `CPUS_ALL_REGIONS` 12 y `SSD_TOTAL_GB` 250 (`CLAUDE.md` §2).
  No cabe un clúster por aplicación: la aplicación nueva **comparte el
  clúster** del entorno, en su propio espacio de nombres.
- **Un solo proyecto** para dev, qa y prod: el aislamiento entre aplicaciones
  es por cuenta de servicio, base de datos y bucket, no por proyecto.

## Parte A — hoy, en el sandbox

En los ejemplos la aplicación se llama `pagos`. Sustituye el nombre; usa
minúsculas, dígitos y guiones, y revisa que `bnt-<entorno>-<app>` quepa en los
30 caracteres de un ID de cuenta de servicio.

### A.1 Decidir antes de escribir código

| Pregunta | Por qué importa |
|---|---|
| ¿Qué roles de **proyecto** necesita la cuenta? | La cuenta de apply solo puede dar 7 (ver A.3). Cualquier otro bloquea el Apply hasta cambiar `0-bootstrap` |
| ¿Necesita base de datos propia o le basta una base en la instancia del entorno? | Una instancia nueva cuesta y, en prod, trae HA y réplica en us-east4. Una base más en la instancia existente no |
| ¿Abre algún puerto a otro rango (oficina, balanceador)? | El cableado de reglas extra de firewall no existe en las raíces (ver A.7) |
| ¿En qué entornos? | qa no corre en el pipeline hoy (ver A.9) |

### A.2 Cuenta de servicio (por entorno)

En `stages/5-workloads/envs/<entorno>/`, en un archivo nuevo por aplicación
(como ya se hace con `redis.tf`, `run.tf` o `llm.tf`), p. ej. `app-pagos.tf`:

- `google_service_account` con `account_id = "bnt-${local.env}-pagos"`.
- **No existe** un recurso compartido para "cuentas de aplicaciones": se copia
  el patrón de `google_service_account.app` de `main.tf`.

Si la aplicación necesita que la cuenta de apply actúe como su cuenta (por
ejemplo, si un servicio de Cloud Run o una VM corre con ella), da
`roles/iam.serviceAccountUser` **sobre esa cuenta**, no sobre el proyecto, con
el mismo patrón de `google_service_account_iam_member.apply_act_as` de
`modules/cloud-run/main.tf` (CIS 1.6 y 1.8, PR #121). Para pods de GKE no hace
falta: los pods no corren "como" la cuenta desde Terraform, la obtienen por
Workload Identity.

### A.3 Roles de proyecto (el bloqueo más probable)

La cuenta de apply tiene `roles/resourcemanager.projectIamAdmin` con una
condición (`apply_limited_iam_admin`, `stages/0-bootstrap/iam.tf`) que solo le
deja otorgar o quitar los roles de `local.apply_grantable_roles`:

```
roles/logging.logWriter          roles/monitoring.metricWriter
roles/monitoring.viewer          roles/stackdriver.resourceMetadata.writer
roles/artifactregistry.reader    roles/cloudsql.client
roles/cloudsql.instanceUser
```

- Si la aplicación solo necesita Cloud SQL, agrega
  `google_project_iam_member` con `roles/cloudsql.client` y
  `roles/cloudsql.instanceUser` para su cuenta, como `google_project_iam_member.app`.
- **Cualquier otro rol de proyecto** (Pub/Sub, BigQuery, etc.) falla en el
  Apply con un 403 hasta que se agregue a `apply_grantable_roles`. Eso es un
  cambio en `0-bootstrap`, que **no lo aplica el pipeline**: se aplica en local,
  con el visto bueno del equipo (ADR 0006). Primero ese PR y su apply local,
  luego el de la aplicación.
- Los permisos **sobre un recurso** (un bucket, un secreto, una cuenta) no
  pasan por esa condición. Prefiérelos: son más estrechos.

### A.4 Workload Identity

Agrega un `google_service_account_iam_member` con
`roles/iam.workloadIdentityUser` y miembro
`serviceAccount:${module.gke.workload_identity_pool}[<namespace>/<cuenta de Kubernetes>]`,
copiando `google_service_account_iam_member.app_workload_identity`. Para
`pagos`, por ejemplo, `pagos/pagos`.

- El pool existe hasta que el clúster existe; el módulo `gke` ya hace que su
  salida espere al clúster (lo corrigió el primer apply de dev, `CLAUDE.md` §2).
- **Sin ejercer:** ninguna carga que corre hoy usa el enlace de `app/app`. La
  demo corre con la cuenta de Kubernetes `demo` (`app/demo/k8s/demo.yaml`), sin
  token montado y sin Workload Identity. Que un pod obtenga la identidad de GCP
  por este enlace no está probado en este repo.

### A.5 Base de datos

**Opción recomendada en el sandbox: una base más en la instancia del entorno.**
`modules/cloud-sql` ya acepta las dos entradas necesarias:

- `databases`: hoy no se pasa y vale `["app"]`. Pasa `["app", "pagos"]`.
- `iam_service_accounts`: hoy `{ app = google_service_account.app.email }`.
  Agrega `pagos = google_service_account.pagos.email`. El alias es la llave del
  `for_each` de `google_sql_user.iam`: no lo cambies después o se recrea el
  usuario.

Las dos se pasan en `module "sql"` de `main.tf` del entorno. Ojo: no quites ni
renombres `app`, o el plan borra la base existente.

**Permisos dentro de la base: NO hay camino en el código.** El usuario IAM se
crea sin ningún rol de PostgreSQL, y desde PostgreSQL 15 `PUBLIC` no tiene
`CREATE` en el esquema `public` (`docs/runbooks/simulacro-dr-con-carga.md`,
"Bloqueo 3"). Los `GRANT` los tiene que correr alguien con un rol que pueda
darlos, como hace a mano `app/drill/sql/schema.sql`. En Postgres el usuario se
llama como el correo de la cuenta sin `.gserviceaccount.com`. Esto es deuda:
no hay un usuario administrador gestionado ni un job de migraciones.

**Instancia propia (no recomendada en el sandbox):** otro `module` que llame a
`modules/cloud-sql`. **No se puede hoy sin cambiar el módulo:** el nombre se
arma dentro como `bnt-<entorno>-app-sql[-<name_suffix>]` y la única forma de
distinguir dos instancias sería abusar de `name_suffix`. Además, cada nombre
borrado queda bloqueado unos 7 días (`CLAUDE.md` §2) y en prod cada instancia
lleva HA y réplica en us-east4.

### A.6 Bucket

Otro `module` sobre `modules/storage`, copiando `module "data"`:

- `name = "bnt-${local.env}-pagos-data-${data.google_project.this.number}"`
  (el número del proyecto lo hace único; no lo escribas en el código).
- `kms_key = local.keys["gcs"]` (la llave del entorno; regla 4: CMEK).
- `force_destroy = !var.deletion_protection` y `labels` (ver A.8).
- Un `google_storage_bucket_iam_member` con `roles/storage.objectUser` para la
  cuenta nueva, sobre ese bucket solamente.

### A.7 Red y firewall

- Dentro de su entorno, la aplicación ya habla con el resto del entorno: la
  política de firewall permite el rango propio del entorno
  (`internal_cidrs`) y niega los otros entornos (`stages/3-networks/envs/<entorno>/main.tf`).
- **Abrir un puerto desde otro rango** (oficina, balanceador): el módulo
  `firewall` tiene la entrada `extra_ingress_rules` (prioridad 10000 o más), y
  la salida `firewall_policy_name` de cada entorno dice que ahí se abren los
  puertos de las aplicaciones, **pero ninguna raíz de `3-networks/envs/*` la
  pasa al módulo**. Primero hay que cablear esa variable en la raíz del
  entorno (un PR de red, que revisa `gcp-red-admins`). No existe ni se ha
  probado.
- La entrada desde internet (Cloud Armor y balanceador global) sigue sin
  desplegar: falta dominio (`CLAUDE.md` §2).

### A.8 Etiquetas

`local.labels` usa **una** etiqueta `app` para toda la raíz (`var.app`, por
defecto `workloads`). Para que los recursos de la aplicación nueva se
distingan en costos, pasa a los que aceptan etiquetas (el bucket, una
instancia propia) `merge(local.labels, { app = "pagos" })`. Las cuentas de
servicio no llevan etiquetas. `modules/cloud-sql`, `modules/storage` y los
demás validan que estén `env`, `app`, `owner`, `cost_center` y
`managed_by = terraform`. Si el dueño es otro equipo, cambia también `owner`
en ese `merge`.

Ojo: si la aplicación usa una base dentro de la instancia compartida (A.5), la
instancia conserva las etiquetas de la raíz; la base en sí no lleva etiquetas.

### A.9 Pruebas, CI y Apply

1. Agrega pruebas en `stages/5-workloads/envs/<entorno>/tests/<entorno>.tftest.hcl`
   (proveedor simulado, `command = plan`): la cuenta existe, el enlace de
   Workload Identity apunta a `<namespace>/<cuenta>`, el bucket usa la llave del
   entorno y las etiquetas llevan `app = "pagos"`. Hoy esos archivos tienen 22
   (dev), 13 (qa) y 18 (prod) bloques `run`.
2. Corre `./scripts/verificar.sh` en local (fmt, validate, test, tflint y
   checkov).
3. Abre el PR. El workflow **CI** corre `verificar.sh` y, para cada raíz de la
   variable `TF_ROOTS`, un `terraform plan` con la cuenta de solo lectura que
   comenta en el PR. Revisa que el plan **solo agregue** y no toque `module.sql`
   más allá de la base y el usuario nuevos.
4. Al fusionar, el workflow **Apply** aplica en orden las raíces de `TF_ROOTS`.
   - **dev** (`workloads-dev`): sin aprobación.
   - **qa** (`workloads-qa`): hoy **no** está en `TF_ROOTS`, así que no se
     aplica. Agregarlo es cambiar esa variable del repo (cuesta dinero) y no
     está ensayado para una aplicación.
   - **prod** (`prod` y `workloads-prod`): solo si están en `TF_ROOTS` (hoy no;
     prod se levanta bajo demanda). Cada etapa con cambios pide aprobación en un
     issue: por defecto **2 aprobaciones** y quien lanza la corrida no cuenta.
     Las dos mediciones con prod (24 y 25-26 nov) usaron 1 aprobación de quien
     lanzó la corrida (`PROD_MIN_APPROVALS=1`, `PROD_ALLOW_SELF_APPROVAL=true`,
     ADR 0007): **el flujo de 2 personas distintas no se ha probado.**
5. Al día siguiente, el workflow **Drift** vuelve a planear esas raíces
   (`docs/runbooks/respuesta-a-drift.md`, cuando exista en `main`).

### A.10 Imagen, firma y despliegue en dev

- **Binary Authorization** no necesita cambios por aplicación: la política es
  una por proyecto (`stages/2-security/binauthz.tf`). En
  `bnt-dev-app-gke` está en `DRYRUN` (deja pasar y registra); en todos los
  demás clústeres (qa, prod, DR) aplica la regla por defecto: **sin firma del
  attestor, no corre**. La imagen se refiere por digest, nunca por etiqueta.
- **El workflow Build solo construye una imagen.** Está fijo a
  `IMAGE_NAME: demo`, `CONTEXT: app/demo`, `CLUSTER: bnt-dev-app-gke` y
  `NAMESPACE: app`, y aplica solo `app/demo/k8s/demo.yaml`. Para una segunda
  aplicación **no existe camino**: habría que generalizar `build.yml` (p. ej.
  una matriz por carpeta de `app/`) o agregarle un job. Pendiente, sin diseño.
- Lo que sí sirve tal cual: la cuenta `bnt-common-build` sube y firma (ambos
  digests, índice y plataforma, PR #63) y `bnt-common-deploy` despliega por el
  endpoint DNS de dev (ADR 0013).
- Los manifiestos de la aplicación nueva deben seguir el patrón de
  `demo.yaml`: `runAsNonRoot`, `seccompProfile: RuntimeDefault`, `requests`
  explícitos (Autopilot cobra por lo pedido) y, si usa Workload Identity, la
  cuenta de Kubernetes del paso A.4 con su anotación de la cuenta de GCP.

### A.11 Prod por GitOps

- Prod no se despliega desde fuera: Config Sync jala **un** paquete OCI por
  digest, `us-central1-docker.pkg.dev/<proyecto>/bnt-common-config/prod`
  (`stages/5-workloads/envs/prod/gitops.tf`, ADR 0014).
- **Promover = un PR que pone el digest en `gitops_package_digest`**
  (`stages/5-workloads/envs/prod/variables.tf`; hoy `null` porque prod está
  apagado). El Apply de `workloads-prod` pide sus aprobaciones.
- **El paquete solo contiene `demo.yaml`.** El job `publicar-paquete` de
  `build.yml` empaqueta únicamente `app/demo/k8s/demo.yaml`. Para una segunda
  aplicación habría que agregar sus manifiestos a ese paquete (un solo
  `RootSync`, un solo digest para todas las aplicaciones) o diseñar un
  paquete por aplicación. **No existe ninguna de las dos.**
- Lo medido hasta hoy (prueba del 23 nov y levantamiento del 25-26 nov,
  `docs/runbooks/levantamiento-prod-2026-11-25.md`) fue con la demo sola.

### A.12 Comprobar después del Apply

Solo lectura:

```bash
terraform -chdir=stages/5-workloads/envs/dev plan    # "No changes"
gcloud iam service-accounts list --project=<proyecto> --filter="email:bnt-dev-pagos"
gcloud sql users list --instance=bnt-dev-app-sql --project=<proyecto>
gcloud sql databases list --instance=bnt-dev-app-sql --project=<proyecto>
gcloud storage buckets describe gs://bnt-dev-pagos-data-<número> --format="value(default_kms_key,labels)"
```

Y que el Drift del día siguiente salga en verde en `workloads-dev`.

### A.13 Dar de baja

El orden inverso, por PR. Cuidado con dos cosas:

- Quitar la base de `databases` **borra la base y sus datos** al aplicar. En
  prod la instancia tiene `deletion_protection`, la base no.
- El bucket solo se borra con objetos dentro si `force_destroy` es `true`
  (en dev lo es; en prod no).

## Parte B — con organización (`4-projects`)

> ⚠️ **NUNCA SE HA EJECUTADO.** `stages/4-projects` y `modules/project` son
> código con pruebas de proveedor simulado (ADR 0021): no se han aplicado, no
> están en `TF_ROOTS` ni en ningún workflow, y los nombres de roles y APIs salen
> de memoria, sin confirmar contra GCP. El procedimiento general está en
> `docs/runbooks/aplicar-org-y-proyectos.md`, que tampoco se ha ejecutado.

Con organización, cada aplicación (o cada familia de aplicaciones) podría
tener su propio proyecto por entorno. Lo que el código ya permite:

1. **Agregar el proyecto** en `var.projects` de `stages/4-projects` (en
   `terraform.tfvars`, que no se versiona, o cambiando el valor por defecto
   por PR). Cada entrada es `alias => { folder_key, function, sequence,
   attach_shared_vpc }`:

   ```hcl
   projects = {
     dev        = { folder_key = "dev" }
     qa         = { folder_key = "qa" }
     prod       = { folder_key = "prod" }
     pagos-dev  = { folder_key = "dev",  function = "pagos" }
     pagos-prod = { folder_key = "prod", function = "pagos" }
   }
   ```

   El módulo `project` arma el ID `bnt-<folder_key>-<function>-<nn>`
   (`bnt-dev-pagos-01`): `function` de 2 a 15 caracteres, `sequence` de 1 a 99.
   `folder_key` solo acepta `dev`, `qa` o `prod`. Que el ID esté libre en GCP no
   se puede comprobar sin aplicar (ADR 0021, desviación 6).
2. Lo que el módulo `project` le pone a cada proyecto: carpeta del entorno (de
   `1-org`), cuenta de facturación (`billing_account`, **TODO**: valor real
   pendiente), las APIs de `var.apis`, sin red `default`, cuenta por defecto
   deshabilitada, `deletion_policy = PREVENT` y, con `attach_shared_vpc = true`,
   el adjunto al proyecto host de `3-networks/<entorno>`.
3. Los proyectos de `folder_key = "prod"` entran solos al perímetro de VPC
   Service Controls (`module.vpc_sc`, en dry-run por defecto).
4. **Etiquetas:** `4-projects` fija `app = "workloads"` y
   `owner = "gcp-desarrolladores"` en `local.base_labels` para **todos** los
   proyectos. Un proyecto de `pagos` saldría etiquetado como `workloads`.
   Cambiarlo es un PR a `4-projects` que no existe.

Lo que **falta** para que la aplicación corra en su proyecto (nada de esto
existe):

- `5-workloads` no sabe de proyectos de `4-projects`: toma `project_id` del
  estado de `3-networks/<entorno>` (`local.project_id = local.network.project_id`).
  Desplegar en `bnt-dev-pagos-01` pide una raíz o un cambio de `5-workloads`
  que lea `project_ids` de `4-projects`. Es el mismo hueco de la sección 3.4 de
  `aplicar-org-y-proyectos.md` (la migración del sandbox no está diseñada).
- Las cuentas de plan y apply de `0-bootstrap` tienen sus roles en el proyecto
  sandbox, no en proyectos nuevos; y el orden entre `3-networks` y `4-projects`
  es circular (ADR 0021, desviación 2).
- Las llaves de CMEK de 2-security están por entorno, no por proyecto ni por
  aplicación.
- `TF_ROOTS` y los workflows no tienen raíz para `4-projects` (tampoco
  drift).

## Resumen de lo no ensayado

| Paso | Estado |
|---|---|
| Dar de alta una segunda aplicación (toda la parte A) | Nunca ensayado |
| Rol de proyecto fuera de `apply_grantable_roles` (A.3) | Bloqueado hasta cambiar y aplicar `0-bootstrap` en local |
| Workload Identity usado por un pod (A.4) | El enlace `app/app` existe; ningún pod lo usa |
| `GRANT` dentro de la base (A.5) | Sin camino en el código; a mano |
| Instancia de Cloud SQL propia (A.5) | Imposible sin cambiar `modules/cloud-sql` |
| Puerto nuevo con `extra_ingress_rules` (A.7) | Variable sin cablear en las raíces |
| Segunda imagen en el Build (A.10) | No existe |
| Segunda aplicación en el paquete de prod (A.11) | No existe |
| `workloads-qa` en el pipeline (A.9) | Código y pruebas; fuera de `TF_ROOTS` |
| Aprobación de prod con 2 personas distintas (A.9) | Nunca probado |
| Toda la parte B (`4-projects`) | **Nunca ejecutado** |
