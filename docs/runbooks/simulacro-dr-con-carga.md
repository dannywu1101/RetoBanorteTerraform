# Runbook — simulacro de DR con carga

> **Ejecutado el 26 de noviembre de 2026** (resultado y limitaciones en `levantamiento-prod-2026-11-25.md`: RTO de la app 87.7 s, de los datos 93.6 s, 9.73 % de fallidas, **RPO no válido**). Lo que sigue es el procedimiento tal como se escribió.
>
> Escrito el 24 de noviembre de 2026. Las herramientas
> (`app/drill/`, `scripts/simulacro-*`) se probaron **solo en local**: el
> escritor contra un PostgreSQL local, el generador de tráfico contra un
> servidor HTTP local y el script de medición con datos ficticios. Nada se
> probó contra GCP. Hay **cuatro bloqueos** (sección 3) que el dueño tiene que
> resolver antes de gastar en levantar prod.

Sigue al [simulacro del 22 de noviembre](simulacro-dr-2026-11-22.md), que se
hizo **sin carga** (RPO 4.5 s por la métrica de atraso; promoción en 36 s) y
complementa a [conmutacion-dr.md](conmutacion-dr.md).

**Meta:** con tráfico constante contra la aplicación y escrituras continuas a
Cloud SQL, cortar us-central1, promover la réplica, tener la app arriba en
us-east4 y medir RPO, RTO y el porcentaje de solicitudes fallidas.

## 1. Qué se mide (y por qué son medidas separadas)

La aplicación de demostración (`app/demo/`) es una página estática en nginx:
**no tiene ningún endpoint que lea o escriba la base**. Por eso "la app arriba"
y "los datos" se miden por separado, con dos cargas distintas:

| Medida | Carga | Definición exacta (`scripts/simulacro_medir.py`) |
|---|---|---|
| **RPO (filas)** | escritor (`app/drill/writer.sh`) | filas que el escritor de us-central1 vio **confirmadas** con hora ≤ corte y que **no** están en la base promovida |
| **RPO (s)** | igual | de la última fila conservada antes del primer hueco a la última fila perdida; 0 si no se perdió nada |
| **RTO de datos** | escritor de DR | del corte al primer `INSERT` confirmado en la base promovida |
| **RTO de la app** | tráfico (`app/drill/traffic.py`) | del corte a la primera respuesta 2xx medida en us-east4 |
| **Solicitudes fallidas (%)** | tráfico | en la ventana [corte, corte + `--window-s`], solicitudes de us-east4 que no fueron 2xx |

- **"Confirmada"** quiere decir que `psql` salió con 0 (resultado `ok`) o que la
  fila ya existía al reintentar (`dup`: el intento anterior sí se guardó). La
  fuente de verdad es el registro del escritor, no una consulta posterior. El
  volcado de la primaria (`primary.csv`) sirve solo como cruce.
- **Filas confirmadas después del corte:** el escritor de us-central1 sigue
  vivo unos segundos (la primaria no se apaga, sección 2). Esas filas se
  reportan aparte y **no cuentan** para el RPO.
- **El RTO de datos y el de la app no se pueden sumar ni comparar** como si
  fueran uno solo: miden caminos distintos. Una app real que use la base
  tendría un RTO de al menos el mayor de los dos.
- **Las fallidas son casi una función del RTO.** No hay un punto de entrada
  común a las dos regiones (sección 3, bloqueo 5). Cada clúster tiene su
  propio generador, y la medición supone un cliente que cambia a us-east4
  justo en el corte, que es lo más favorable. Así que el porcentaje sale
  ≈ RTO de la app / ventana. Lo que sí aporta son los errores **después** de la
  recuperación.

El script sale con código 2 y escribe `SIN RECUPERACIÓN` si la app (o los
datos, con `--dr-writes`) no volvió dentro de lo registrado; con 1 si los
archivos no sirven.

## 2. Qué significa "cortar us-central1"

Una región real no se puede tirar. Fuentes consultadas el **2026-11-24**:

| Página oficial | Qué dice (paráfrasis) |
|---|---|
| [Start, stop, and restart instances](https://docs.cloud.google.com/sql/docs/postgres/start-stop-restart-instance) | Detener es poner la política de activación en `NEVER`. `NEVER` no se admite en réplicas de lectura y una réplica no se puede detener. **No dice** si se puede detener una primaria que tiene réplicas ni qué les pasa |
| [Manage read replicas](https://docs.cloud.google.com/sql/docs/postgres/replication/manage-replicas) | Deshabilitar la replicación (`--no-enable-database-replication`) no detiene la réplica: queda de solo lectura y deja de seguir a la primaria. Se puede volver a habilitar, borrar o **promover**. Promover detiene la replicación y la convierte en primaria independiente. Si la primaria sigue viva, la guía pide parar las escrituras y esperar atraso 0 (eso es una migración planeada, no un desastre) |
| [Cross-region replicas](https://docs.cloud.google.com/sql/docs/postgres/replication/cross-region-replicas) | La promoción es manual. La réplica promovida **conserva su nombre**. Después hay que recrear las réplicas. La conmutación automática a una "réplica de DR" (replica failover / switchover) se documenta **solo para Enterprise Plus**; prod usa `ENTERPRISE` (`modules/cloud-sql/main.tf`) |

**Definición que usa este simulacro.** `T_corte` es la hora de inicio, según
Google, de la operación que deshabilita la replicación:

1. `gcloud sql instances patch <réplica> --no-enable-database-replication`. La
   réplica se congela con lo que tenía. Es lo más parecido a "la primaria
   desapareció": lo confirmado en la primaria que no alcanzó a llegar se
   pierde.
2. Desde `T_corte`, us-central1 **cuenta como caída**. La medición ignora su
   tráfico y no cuenta como RPO las filas que el escritor confirme después.
3. Se promueve la réplica, ya congelada.

`T_corte` se toma de `gcloud sql operations list` (`startTime`) y no del reloj
de quien opera. Así el RTO compara relojes de Google: los pods de GKE y Cloud
SQL. Es conservador: lo que la réplica recibió entre el inicio y el fin de la
operación aparece como "después del corte, presentes".

**Sin verificar: que deshabilitar la replicación de verdad congele la réplica.**
La documentación dice que la réplica "deja de replicar", pero no dice cómo. Si
Cloud SQL solo pausa la *aplicación* del WAL y la réplica lo sigue recibiendo,
la promoción aplicaría todo lo recibido. El escritor de us-central1 sigue vivo
~30 s después del corte, así que el RPO saldría 0 por construcción. Por eso:

- **Comprobación durante el simulacro** (paso 6.3-1b): en la réplica, `SELECT status, latest_end_lsn FROM pg_stat_wal_receiver;` dos veces, con ~10 s de diferencia y mientras la primaria sigue recibiendo escrituras. Solo hay congelamiento si no hay receptor o si el LSN no se mueve.
- **Regla de validez:** `simulacro_medir.py --freeze-end <endTime de la operación>`. Si la promovida tiene filas de us-central1 posteriores a esa hora, imprime `RPO NO VÁLIDO` (`rpo_valido: false`).
- **Si no congela:** el simulacro solo mide el RTO y la promoción bajo carga. El RPO se toma de la métrica `replica_lag`, como el 22 nov. Alternativa sin probar: detener el escritor de us-central1 en el mismo instante del corte. Así el RPO sale del atraso real en ese momento, pero mide un corte "limpio", no uno a media escritura.

**Reversible hasta la promoción.** El paso 1 se deshace con
`--enable-database-replication`. El paso 3 **no se deshace**; ver la sección 7.

**Alternativas descartadas:**

| Alternativa | Por qué no |
|---|---|
| Detener la primaria (`NEVER`) | No está documentado para una primaria con réplicas (no confirmado). Además la primaria viva hace falta para el cruce del RPO, y sería un cambio a mano en prod que Terraform vería como deriva |
| Promover directo, sin congelar | La promoción tarda ~36 s (22 nov). En ese lapso no se sabe en qué instante dejó de replicar, y el RPO quedaría borroso |
| Quitar la red autorizada | No aplica: Cloud SQL solo tiene IP privada y no hay redes autorizadas |
| Escalar la app de us-central1 a 0 | Config Sync lo revierte en menos de 20 s (prueba del 23 nov, ADR 0014). Y no toca la base |

**Lo que este corte NO simula:**

- La red, el plano de control de GKE, Cloud NAT y el DNS de us-central1 siguen funcionando.
- **Artifact Registry** (imágenes y paquete de GitOps), el **bucket de estado** y el keyring **`common-usc1`** (llave de firma, llaves de los repositorios) viven en us-central1 y siguen disponibles. En una caída real, el clúster de DR **no podría jalar imágenes** de ahí. Es un hueco de diseño, no del simulacro.
- Los clientes: no hay balanceador global ni DNS que cambie de región (bloqueo 5).
- El atraso de la réplica bajo una falla real: aquí la primaria nunca se degrada.
- El regreso a us-central1 (paso 6 de `conmutacion-dr.md`).

## 3. Bloqueos: decisiones del dueño antes del simulacro

Nada de esto se cambió. Cada punto es una decisión.

### Bloqueo 1 — Binary Authorization bloquea las imágenes del simulacro

- La política (`stages/2-security/binauthz.tf`, `modules/binary-authorization/main.tf`) tiene solo una regla por defecto (`REQUIRE_ATTESTATION` + `ENFORCE`) y reglas por clúster: dev en `DRYRUN`, y **ni prod ni el de DR están exentos**. No hay excepción por espacio de nombres ni lista de imágenes permitidas (`admissionWhitelistPatterns`).
- Las 3 imágenes de `app/drill/images.env` son públicas y oficiales (proxy, postgres, python), fijadas por digest, y **no llevan nuestra firma**. La política de sistema de Google (`global_policy_evaluation_mode = ENABLE`) exime imágenes de sistema de GKE. La [referencia de la política](https://docs.cloud.google.com/binary-authorization/docs/policy-yaml-reference) no lista `gcr.io/cloud-sql-connectors`: **hay que suponer que también se bloquea**.

| Opción | Efecto |
|---|---|
| **A (elegida)** Copiar las 3 imágenes a `bnt-common-images` y firmarlas (el índice **y** la imagen `linux/amd64`, como hace el workflow Build) | No debilita la política. Construido en `.github/workflows/drill-images.yml` (ver abajo), **nunca ejecutado** |
| B Regla `DRYRUN` temporal para los clústeres de prod en el simulacro | Cambia la política de prod, aunque sea por PR. El simulacro dejaría de probar que prod solo corre imágenes firmadas |
| C `admissionWhitelistPatterns` con esos digests | También es cambiar la política. Más angosto que B |

**Opción A, cómo se usa.** El workflow "Imágenes del simulacro" se lanza a mano
(`workflow_dispatch`) y solo funciona desde `main` (la cuenta `bnt-common-build`
solo se acepta desde ahí). Por cada imagen de `app/drill/images.env`:

1. La copia con `oras cp` a `<repositorio>/drill/<nombre>`, con todo el índice
   (todas las plataformas): la copia es byte a byte y **el digest no cambia**.
   El workflow lo comprueba y falla si cambiara. Si la copia ya existe, no la
   vuelve a copiar (las etiquetas son inmutables) pero firma y comprueba igual.
2. Firma el índice y la imagen `linux/amd64` y comprueba que las firmas aparecen.
3. Escribe en el resumen de la corrida los dos digests de cada imagen.

`scripts/simulacro-render.sh` arma por defecto la referencia a la copia
(`us-central1-docker.pkg.dev/$PROJECT_ID/bnt-common-images/drill/<nombre>@<digest de origen>`);
el ID del proyecto no se guarda en el repo. Con `IMAGE_ORIGIN=upstream` usa las
públicas sin firma (solo sirven en dev, en `DRYRUN`).

Sin probar: nada de esto ha corrido contra GCP. En particular, que `oras cp`
copie desde gcr.io y Docker Hub sin cambiar el digest (se espera, porque copia
los manifiestos tal cual), el texto exacto con que Artifact Registry dice "no
existe" y el límite de descargas anónimas de Docker Hub desde los runners de
GitHub.

### Bloqueo 2 — Cómo se llega a los clústeres de prod

El simulacro necesita `kubectl apply` (cargas), `kubectl logs` y `kubectl exec`
(exportar) en **los dos** clústeres. El de prod tiene el endpoint cerrado: no
tiene `deploy_from_pipeline` (eso existe solo en dev, ADR 0013) y el
despliegue es por GitOps (ADR 0014). El de DR (PR #99) tampoco tiene Config
Sync conectado.

| Opción | Choque |
|---|---|
| A Variable de repo `PROD_DNS_ENDPOINT = true` (PR #107, `dns_endpoint_external_access` en `5-workloads/prod`): abre el endpoint DNS con IAM de los dos clústeres de prod, aplicada por el pipeline | Ya existe. Puesta **antes** de lanzar el Apply que levanta prod no cuesta una aprobación aparte; cerrarla (borrarla y volver a correr el Apply) pasa por la aprobación de `workloads-prod` |
| B Una /32 temporal en `master_authorized_cidrs` (la variable ya existe en prod y se hereda al de DR) con un apply **local** | **Choca con "nada se aplica a mano en prod"** (CLAUDE.md §5). Es lo que se hizo en la prueba de GitOps del 23 nov |
| C Meter las cargas en el paquete de GitOps | Hace falta cambiar el job `publicar-paquete`. Config Sync no está en el clúster de DR. Y `logs` y `exec` siguen necesitando acceso. Respaldo: los registros también llegan a Cloud Logging |

**No se decide aquí.** Con B, el comando lleva `-var` y al terminar se vuelve a
aplicar vacío, como dice `variables.tf`.

### Bloqueo 3 — El usuario IAM de la app no puede crear la tabla

- El módulo `cloud-sql` crea la base `app` y el usuario IAM de `bnt-prod-app`, sin roles de base de datos. La [documentación de usuarios](https://docs.cloud.google.com/sql/docs/postgres/users) dice que un usuario IAM no recibe ningún rol de forma automática.
- Desde PostgreSQL 15, `PUBLIC` no tiene `CREATE` en el esquema `public`.
- El repo no tiene usuario integrado ni contraseña.
- **Sin verificar en GCP**, pero lo esperado es que `CREATE TABLE` como `bnt-prod-app` falle.
- Las tablas temporales no sirven: no se replican.

`app/drill/sql/schema.sql` tiene la tabla y el `GRANT`. Alguien con
`cloudsqlsuperuser` tiene que correrlo **una vez** en la primaria.

| Opción | Choque |
|---|---|
| A Dar un rol de base al usuario IAM desde Terraform | Falta confirmar que `google_sql_user` en el proveedor 6.50.0 acepta roles de base de datos (no verificado). Un rol amplio para la app es más privilegio del que necesita |
| B Poner una contraseña temporal a `postgres` con `gcloud sql users set-password`, correr `schema.sql` y quitarla | Paso a mano en prod con un secreto, aunque sea por minutos |

**Elegida: B (decisión del equipo, 24 nov 2026).** La A no se puede en el
proveedor del repo: `google_sql_user` recibe `database_roles` hasta la versión
7.18.0 (changelog del proveedor, 3 feb 2026), el repo está en 6.50.0 y, aun
subiendo de versión mayor, el único rol que se puede dar sin SQL previo es
`cloudsqlsuperuser`. **Es una excepción documentada a "nada a mano en prod"**,
como el borrado de la red `default` (ADR 0016): un solo paso, con la contraseña
solo en memoria y cambiada al terminar.

Pasos (con prod arriba y el endpoint DNS del clúster abierto, `PROD_DNS_ENDPOINT=true`):

1. Poner la contraseña sin que quede en el historial ni en la lista de
   procesos (`--prompt-for-password` la pide por la terminal):
   `gcloud sql users set-password postgres --instance=<instancia primaria> --project=<proyecto> --prompt-for-password`.
   Generarla en el momento (p. ej. `openssl rand -base64 24`) y no guardarla
   en ningún archivo.
2. Levantar un pod temporal en el espacio del simulacro con la imagen
   `drill/postgres` y un proxy **sin** `--auto-iam-authn` (el de los
   escritores lo lleva; **sin verificar** si ese proxy acepta también un
   usuario con contraseña, por eso uno aparte).
3. Desde ese pod, como `postgres`: correr `app/drill/sql/schema.sql` en la
   base `app`, quitando el comentario del `GRANT` y sustituyendo `APP_DB_USER`
   por el correo de `bnt-prod-app` sin `.gserviceaccount.com`. La
   contraseña se escribe cuando `psql` la pide; no va en una variable ni en un
   Secret.
4. Comprobar: `\dp drill_writes` muestra `SELECT` e `INSERT` para el usuario
   de la app, y un `INSERT` del escritor con login IAM entra.
5. Cambiar la contraseña por otra al azar que no se guarda
   (`openssl rand -base64 32`, otra vez con `--prompt-for-password`) y borrar
   el pod temporal. Una contraseña que nadie conoce equivale a quitarla.
6. Registrar en la evidencia del simulacro la hora de los pasos 1 y 5 (cuánto
   tiempo existió una contraseña conocida).

La réplica recibe la tabla y el `GRANT` por replicación: no se repite en
us-east4. **Nada de esto se ha ejecutado.**

### Bloqueo 4 — La app de demostración no usa la base

Por eso hay dos RTO (sección 1). Si el dueño quiere un solo RTO de punta a
punta, hace falta una app con un endpoint que lea la base, y eso es desarrollo
de aplicación (fuera de alcance del reto).

### Bloqueo 5 — No hay un punto de entrada común a las dos regiones

- No hay dominio ni balanceador global (ADR 0009), y prod no tiene balanceador interno.
- El `Service` `demo` es `ClusterIP`.
- **No** se usa `Service type: LoadBalancer`: crearía reglas de reenvío fuera de Terraform y rompería el inventario de activos (ADR 0016).
- Se usa un generador por clúster contra su `Service` local. Consecuencia: las fallidas ≈ RTO / ventana (sección 1).

### Además: la app tiene que llegar al clúster de DR

El paquete de GitOps no está conectado en el clúster de DR. La app (`demo`,
ya firmada) llega por el mismo camino que se elija en el bloqueo 2.

**Variante en frío (la que se mide):** `demo` **no** corre en us-east4 antes
del corte y se despliega en `T_corte`. Ese es el RTO honesto. En caliente
(desplegada desde antes), el RTO de la app sale ≈ 0 y no mide nada.

## 4. Cuota (medida el 24 nov 2026) y costo

- **vCPU:** 12 para **todo el proyecto**, compartidos entre regiones.
- **SSD:** 250 GB **por región**. Cada nodo de Autopilot usa 100 GB.
- **dev en 0 nodos** antes de empezar (y el LLM, Redis, Cloud Run e ILB de dev apagados).

Lo que pide el simulacro dentro de GKE: en cada clúster, el escritor (2
contenedores, 0.5 vCPU) y el tráfico (0.25 vCPU), además de `demo` (0.25) y,
en us-central1, Config Sync. **ESTIMACIÓN, sin medir:** 2 nodos por clúster.
Eso da ~200 GB de SSD por región (cabe) y entre 8 y 10 vCPU en total (justo).
Si no cabe, quitar primero el generador de us-central1: su tráfico solo sirve
de línea base.

Costo: prod completo (Cloud SQL `db-custom-2-7680` con alta disponibilidad +
réplica, 2 clústeres) mientras dure. No se estimó en dólares.

## 5. Aprobaciones del pipeline y tiempo (ESTIMACIÓN)

- Cada etapa de prod **con cambios** pide 1 aprobación de **2 personas distintas de quien lanza** la corrida.
- Cada aprobación **caduca a las 6 horas** (`timeout-minutes: 360` en `prod-approval` y `workloads-prod-approval` de `.github/workflows/apply.yml`, PR #104; antes eran 60 min).
- Una etapa sin cambios no pide nada.

| Momento | Etapas con aprobación |
|---|---|
| Levantar prod (red, luego cómputo y datos con `dr_cluster_enabled = true` y un `PROD_SQL_NAME_SUFFIX` nuevo) | 2: red de prod + `workloads-prod` |
| Abrir el acceso (bloqueo 2-A) | 0 si `PROD_DNS_ENDPOINT` se pone antes de levantar prod; 1 si se pone después |
| Cerrar el acceso (2-A) | 1 |
| Destruir | Hasta hoy prod se destruyó en local (simulacros del 22 y 23 nov). Decisión del dueño |

**Total ESTIMADO: 2 o 3 etapas con aprobación (4 a 6 aprobaciones).**

Tiempo **ESTIMADO** (las aprobaciones no se pueden prever):

| Tramo | Estimado | Base |
|---|---|---|
| Red de prod | 1–2 min | 1 min 9 s (23 nov) |
| Cómputo y datos de prod (HA + réplica) y clúster de DR en paralelo | 12–15 min | 11 min 26 s (23 nov); el clúster solo tardó 7 min 19 s |
| Tabla, cargas y calentamiento | 15 min | 10 min de carga estable antes del corte |
| Corte, promoción y recuperación | 2–10 min | promoción en 36 s (22 nov); el resto se mide |
| Observación tras la recuperación | 15 min | |
| Exportar, medir y destruir | 20 min | |
| **Total sin esperas de aprobación** | **~65–80 min** | |

## 6. Procedimiento

`PROYECTO` = ID del proyecto (no se escribe en el repo). `CTX_USC1` y
`CTX_USE4` = contextos de `kubectl` de cada clúster. `SQL` = nombre de la
primaria (`bnt-prod-app-sql-<sufijo>`).

### 6.0 Ensayo en dev (recomendado antes de pagar prod)

Dev tiene Cloud SQL (`bnt-dev-app-sql`) y Binary Authorization en `DRYRUN`:
las imágenes públicas pasan. Ahí se prueba **todo menos la promoción** (dev no
tiene réplica): proxy, login IAM, el bloqueo 3, escritor, tráfico,
exportación y medición.

```bash
PROJECT_ID=PROYECTO ENVIRONMENT=dev scripts/simulacro-render.sh usc1 > /tmp/carga-dev.yaml
```

Si el workflow "Imágenes del simulacro" todavía no corrió, las copias no
existen: agregar `IMAGE_ORIGIN=upstream` para usar las públicas (dev las deja
pasar en `DRYRUN`). Para prod y DR hacen falta las copias firmadas.

Sigue haciendo falta el bloqueo 3 (la tabla) y acceso a dev (una /32 en
`master_authorized_cidrs` de dev, permitida en dev).

### 6.1 Antes

| # | Paso | Se cronometra |
|---|---|---|
| 0 | El PR #99 (clúster de DR y rangos de GKE de us-east4) y el #107 (`PROD_DNS_ENDPOINT`) ya están en `main`. Lanzar antes el workflow "Imágenes del simulacro" (bloqueo 1) | — |
| 1 | Resolver los bloqueos 1, 2 y 3. **Congelar `main`**: durante el simulacro no se fusiona nada (un Apply de prod en medio rompería la topología) | — |
| 2 | dev en 0 nodos; revisar la cuota (sección 4) | — |
| 3 | Poner las variables de repo (`TF_ROOTS` con `prod` y `workloads-prod`, `PROD_SQL_NAME_SUFFIX` con un sufijo sin usar en los últimos ~7 días, `PROD_DNS_ENDPOINT = true`) **antes** de fusionar. Luego un solo PR con `dr_cluster_enabled = true` y `gitops_package_digest` (las dos son código: no tienen variable de repo). Al fusionarlo, el Apply corre solo, con sus 2 etapas de aprobación. **Esperado:** con `prod` y `workloads-prod` ya en `TF_ROOTS`, el plan del CI de ese PR (matriz sobre `TF_ROOTS`) puede fallar en `workloads-prod`, porque la red de prod todavía no está completa (no comprobado); no bloquea la fusión (no hay protección de rama). El drift diario también planea prod mientras esté arriba | inicio y fin de cada job (resumen del workflow) |
| 3b | **El digest de GitOps no es opcional para este simulacro:** sin él, Config Sync no se configura, no existen el espacio `app` ni el Service `demo` en us-central1, y el render de `usc1` falla al aplicar (espacio inexistente) y el tráfico no tiene a quién pegarle | — |
| 4 | Crear la tabla en la primaria con `app/drill/sql/schema.sql` (bloqueo 3) | — |

### 6.2 Carga

En el clúster de DR todavía no existe el espacio `app` (lo crea el paquete de
`demo`, que llega hasta el corte): crearlo antes con
`kubectl --context "$CTX_USE4" create namespace app`.

Credenciales por el endpoint DNS (con `PROD_DNS_ENDPOINT = true`):
`gcloud container clusters get-credentials bnt-prod-app-gke --region=us-central1 --dns-endpoint --project=PROYECTO`
y lo mismo con `bnt-prod-app-gke-dr --region=us-east4`.

**Inventario de activos:** las cargas del simulacro (`drill-*`, la cuenta
`app/app` y el ConfigMap `drill-scripts`) se crean con `kubectl` y no están en
`app/demo/k8s` (el espacio `app` sí está, así que cuenta como administrado):
`scripts/inventario-activos.sh` las cuenta como **sin administrar** y con
`--estricto` sale con 1. Medir el inventario antes de aplicar la carga o
después de borrarla, no durante.

```bash
# us-central1: escritor contra la primaria y tráfico contra demo
PROJECT_ID=PROYECTO SQL_INSTANCE=SQL scripts/simulacro-render.sh usc1 | kubectl --context "$CTX_USC1" apply -f -
# us-east4: tráfico (falla hasta que llegue demo) y escritor contra la RÉPLICA
# (falla con "read-only" hasta la promoción; su primer ok es el RTO de datos)
PROJECT_ID=PROYECTO SQL_INSTANCE=SQL scripts/simulacro-render.sh use4 | kubectl --context "$CTX_USE4" apply -f -
```

- Seguir los 4 registros a archivos locales desde el inicio (`kubectl logs -f deployment/drill-writer -c writer > ...`). `simulacro-exportar.sh` además toma una copia completa al final.
- Esperar **10 min** de carga estable. Comprobar que el escritor de us-central1 confirma ~5 filas por segundo y que el atraso de la réplica (`cloudsql.googleapis.com/database/replication/replica_lag`) es estable. Anotar el atraso.

### 6.3 Corte y promoción

| # | Paso | Se cronometra |
|---|---|---|
| 1 | `gcloud sql instances patch SQL-dr --no-enable-database-replication --project=PROYECTO` | **`T_corte`** = `startTime` de esa operación; **`T_congelado`** = su `endTime` |
| 1b | Comprobar el congelamiento (sección 2): `pg_stat_wal_receiver` dos veces en la réplica, con ~10 s de diferencia. Se puede usar el escritor de DR: `kubectl exec ... -c writer -- psql -X -c "..."` | LSN y hora de cada consulta |
| 2 | Desplegar `demo` en el clúster de DR (variante en frío, sección 3), con el comando de abajo | hora del apply |
| 3 | `gcloud sql instances promote-replica SQL-dr --project=PROYECTO` (**irreversible**) | `startTime` y `endTime` |
| 4 | Esperar el primer `ok` del escritor de DR y la primera 2xx del tráfico de DR | lo calcula la medición |
| 5 | ~30 s después del corte: `scripts/simulacro-exportar.sh usc1 <carpeta>` y **borrar la carga de us-central1** (`kubectl delete deployment drill-writer drill-traffic -n app`). La primaria vieja sigue aceptando escrituras: nadie debe escribirle (split-brain) | — |

Paso 2, desplegar `demo` en el clúster de DR. `DEMO_IMAGE` es la misma imagen
firmada, por digest, que despliega el paquete de GitOps ("Imagen que despliega"
en el resumen del Build):

```bash
DEMO_IMAGE=us-central1-docker.pkg.dev/PROYECTO/bnt-common-images/demo@sha256:...
sed "s|IMAGE_PLACEHOLDER|$DEMO_IMAGE|" app/demo/k8s/demo.yaml | kubectl --context "$CTX_USE4" apply -f -
```

```bash
gcloud sql operations list --instance=SQL-dr --project=PROYECTO --limit=5 \
  --format="table(operationType,status,startTime,endTime)"
```

### 6.4 Medición

Tras 15 min de observación:

```bash
scripts/simulacro-exportar.sh use4 <carpeta>
scripts/simulacro-exportar.sh promovida <carpeta>
python3 scripts/simulacro_medir.py --cut "<T_corte>" --freeze-end "<T_congelado>" \
  --writes <carpeta>/writes-usc1.log --promoted <carpeta>/promoted.csv \
  --requests <carpeta>/traffic-usc1.log <carpeta>/traffic-use4.log \
  --dr-writes <carpeta>/writes-use4.log --window-s 900 --json <carpeta>/resultado.json
```

- Cruce: toda fila con `ok` o `dup` del escritor de us-central1 debe estar en `primary.csv`. Si falta alguna, el registro o el escritor tienen un error y el RPO no vale.
- Escribir la evidencia en `docs/runbooks/simulacro-dr-con-carga-<fecha>.md`: resultado, línea de tiempo con las horas de las operaciones, atraso antes del corte y limitaciones (sección 2).

## 7. Vuelta atrás y limpieza

- **Antes de la promoción** todo se deshace: `--enable-database-replication` y borrar las cargas.
- **Después de la promoción**, el estado de Terraform ya no coincide: `dr_replica` dice que es réplica de la primaria. **El siguiente plan de `workloads-prod` querrá reemplazarla, y eso borra los datos promovidos.** Los aprobadores deben **negar** cualquier aprobación de `workloads-prod` hasta destruir.
- Limpieza:
  1. Borrar las cargas de los dos clústeres (`kubectl delete -f` del render), incluida la cuenta `app/app`.
  2. Cerrar el acceso (bloqueo 2).
  3. Destruir prod como en los simulacros anteriores (`deletion_protection = false` a propósito). El nombre de la primaria **y** el de `-dr` quedan bloqueados ~7 días.
  4. Si quedan los 3 restos de la red de prod (PSA), `terraform destroy` en `stages/3-networks/envs/prod`.
  5. Restaurar `TF_ROOTS` y `dr_cluster_enabled = false`, y descongelar `main`.
- En operación real (no simulacro), se seguiría el paso 6 de `conmutacion-dr.md`: réplica nueva desde la promovida y Terraform actualizado por PR.

## 8. Herramientas

| Archivo | Qué hace | Probado |
|---|---|---|
| `app/drill/writer.sh` | Inserta `(writer, seq)` cada 200 ms, reintenta el mismo `seq` si falla, retoma tras un reinicio y registra una línea por intento | En local contra PostgreSQL 17: 20 filas sin huecos con un reinicio en medio; `dup` y `err` provocados a propósito. **No** con el proxy ni con login IAM |
| `app/drill/traffic.py` | N solicitudes por segundo a un URL; registra hora, región y código (000 = sin respuesta) | En local contra `http.server` y contra un puerto cerrado |
| `app/drill/k8s/drill.yaml` | Cuenta `app/app` con Workload Identity, escritor con el proxy como sidecar nativo, generador de tráfico | Render con un ID de ejemplo y lectura con PyYAML (tipos, nombres, imágenes, selectores). `kubectl apply --dry-run=client` **no** sirve sin clúster: igual pide el descubrimiento de la API, aun con `--validate=false` (ensayo del 25 nov) |
| `app/drill/images.env` | Origen público (por digest, 24 nov 2026) y nombre de la copia de las 3 imágenes | — |
| `.github/workflows/drill-images.yml` | Copia las 3 imágenes a `bnt-common-images` sin cambiar el digest y firma índice y `linux/amd64` | `actionlint` y el filtro de plataformas contra los índices reales, en local. **Nunca ejecutado** |
| `app/drill/sql/schema.sql` | Tabla `drill_writes` | En local |
| `scripts/simulacro-render.sh` | Sustituye las variables, arma la referencia a las copias firmadas (o a las públicas con `IMAGE_ORIGIN=upstream`) y el ConfigMap con los scripts | En local, con un ID de proyecto de ejemplo |
| `scripts/simulacro-exportar.sh` | Junta registros y volcados con `kubectl logs` y `exec` | Solo la consulta del volcado, en local |
| `scripts/simulacro_medir.py` | Calcula RPO, RTO y fallidas | `python3 -I -m unittest discover -s scripts -p 'test_simulacro_medir.py'` (con `-I`, la forma `scripts/test_...py` no encuentra el módulo; no hace falta pytest): sin pérdida, con pérdida, sin recuperación, huecos, reintentos y errores de entrada; y de punta a punta con la salida real del escritor local |

Supuestos de las herramientas:

- Conexión nueva por cada fila: es simple y sobrevive a la conmutación, pero puede no llegar a 5 filas por segundo a través del proxy (sin medir).
- Las horas de las filas salen del reloj del pod. El RPO en segundos compara horas del mismo pod. Pero la frontera "antes o después del corte" y la regla `--freeze-end` comparan el reloj del pod de us-central1 con la hora de una operación de Google. El RTO compara esa hora con pods de us-east4. Todo eso depende de que los relojes estén sincronizados (GKE usa el NTP de Google). Un desfase de una fracción de segundo mueve unas pocas filas de un lado al otro del corte.
