# Datacenter virtual en GCP con Terraform — Reto Banorte

Proyecto Integrador del Tec de Monterrey con **Banorte** como socio formador
(*Implementación de redes de área amplia y servicios distribuidos*, Gpo 502).

El entregable es **este repositorio**: Terraform capaz de levantar un datacenter
virtual completo en Google Cloud de forma repetible y auditable, sin pasos
manuales. Entrega final: **3 de diciembre de 2026**.

> **Corte de este README: 25 de noviembre de 2026**, sobre `main` en el merge
> del PR #107 (`f59d13b`).
> Todo corre en un **proyecto sandbox único**, sin organización de GCP. Por eso
> `1-org`, `4-projects` y VPC Service Controls existen solo como código, sin
> desplegar.

## Contenido

- [Qué hay hoy](#qué-hay-hoy)
- [Los 4 objetivos del reto](#los-4-objetivos-del-reto)
- [Novedades](#novedades)
- [En curso y lo que sigue](#en-curso-y-lo-que-sigue)
- [Arquitectura en un minuto](#arquitectura-en-un-minuto)
- [Estructura del repositorio](#estructura-del-repositorio)
- [Cómo desplegar desde cero](#cómo-desplegar-desde-cero)
- [Probar sin tocar GCP](#probar-sin-tocar-gcp)
- [Probar contra el sandbox](#probar-contra-el-sandbox)
- [Pipeline de CI/CD](#pipeline-de-cicd)
- [Interruptores de dev](#interruptores-de-dev)
- [Documentación](#documentación)
- [Reglas no negociables](#reglas-no-negociables)
- [Equipo](#equipo)

## Qué hay hoy

Cifras contadas sobre `main` (`f59d13b`) el 25 de noviembre de 2026.

| Qué | Cuánto |
|---|---|
| Módulos de Terraform | 24 |
| Bloques `run` de `terraform test` | 460 |
| Decisiones de arquitectura (ADR) | 23 |
| Runbooks y evidencias | 14 archivos `.md` y la carpeta `evidencia-2026-11-24` |
| Pull requests fusionados | 97 |
| checkov (en local, `verificar.sh lint`) | 685 pasan, 0 fallan, 84 omitidas; 15 supresiones `#checkov:skip` en el código |

Estado por etapa. "Aplicado" significa desplegado en el sandbox.

| Etapa | Qué crea | Estado |
|---|---|---|
| `0-bootstrap` | Bucket de estado con CMEK, cuentas del pipeline sin llaves, Workload Identity Federation | **Aplicado.** Permanente, se aplica en local ([ADR 0006](docs/adr/0006-bootstrap-permanente-y-wif.md)) |
| `1-org` | Carpetas, grupos, políticas de organización | **Solo código** con pruebas simuladas, sin desplegar: necesita una organización de GCP ([ADR 0021](docs/adr/0021-org-y-proyectos-sin-desplegar.md)) |
| `2-security` | Llaves KMS por entorno, secreto de la VPN, Binary Authorization, repositorios de imágenes | **Aplicado** por el pipeline ([ADR 0008](docs/adr/0008-llaves-y-secretos.md)) |
| `3-networks` | Hub, spokes, firewall, DNS, HA VPN, Cloud Armor | `shared` y `dev` **aplicados**. `qa` y `prod` con código y pruebas; se levantan para medir y se destruyen |
| `4-projects` | Un proyecto por entorno y el perímetro de VPC Service Controls | **Solo código** con pruebas simuladas, sin desplegar: necesita una organización de GCP ([ADR 0021](docs/adr/0021-org-y-proyectos-sin-desplegar.md)) |
| `5-workloads` | GKE Autopilot, Cloud SQL, bucket de datos | `dev` **aplicado**. `prod` con código y pruebas; se levanta para medir y simulacros. `qa` existe como código, nunca aplicado |
| `6-observability` | Logs centrales con CMEK, alertas, tablero | **Aplicado** ([ADR 0010](docs/adr/0010-observabilidad.md)) |
| CI/CD | 6 workflows de GitHub Actions | **Encendido** para 5 raíces ([ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)) |

## Los 4 objetivos del reto

| # | Objetivo | Estado | Evidencia |
|---|---|---|---|
| 1 | Plataforma completa desde cero en menos de 90 min con un solo pipeline | **Parcial.** Medido el 24 nov: 73 recursos de dev, qa y prod en **una corrida** del pipeline, 22 min 32 s de reloj. Con aprobación reducida a 1 persona, y `0-bootstrap`, KMS y la red base no partieron de cero ([límites](#tiempos-medido-y-estimado)) | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| 2 | Cero recursos creados a mano en producción | **Parcial.** Medido el 24 nov con dev, qa y prod arriba: 0 activos sin administrar en lo que el script compara. Desde el PR #103 el script compara también permisos por recurso, reglas de firewall y objetos de Kubernetes; su primera corrida, solo sobre dev, marcó 7 llaves de cuentas de servicio sin administrar. Medido el 25 nov (solo lectura, `gcloud iam service-accounts keys list` en todas las cuentas): **0 administradas por usuarios y 7 administradas por Google**, que no rompen la regla 2. Es un falso positivo: el script no lee el tipo de llave (deuda del script). Solo vale en el sandbox | [inventario](docs/runbooks/inventario-activos-2026-11-23.md), [evidencia del 24 nov](docs/runbooks/evidencia-2026-11-24/) |
| 3 | 99.9 %, RPO ≤ 15 min, RTO ≤ 4 h | **Simulacro sin carga hecho.** Medido el 22 nov: RPO 4.5 s, promoción de la réplica en us-east4 en 36 s. El cálculo con los SLA publicados da **99.74 %, por debajo de la meta** (cálculo, no medición). El simulacro con carga está escrito y nunca se ha ejecutado | [simulacro de DR](docs/runbooks/simulacro-dr-2026-11-22.md), [disponibilidad](docs/disponibilidad.md), [simulacro con carga](docs/runbooks/simulacro-dr-con-carga.md) |
| 4 | CIS GCP Foundations sin hallazgos críticos en Security Command Center | **Sin medir en SCC** (necesita organización). En el código: 42 controles cumplen, 6 no cumplen y 27 no aplican o no se pueden verificar en el sandbox; checkov con 0 fallas | [controles CIS](docs/cis/controles.md), [ADR 0022](docs/adr/0022-controles-cis-que-no-se-cierran.md) |

## Novedades

Lo fusionado el 24 y el 25 de noviembre de 2026 (PR #73 a #108 y #114), por tema.

| Tema | Qué cambió | PR |
|---|---|---|
| Objetivo 1 | **dev, qa y prod en una sola corrida del pipeline**: 73 recursos, 22 min 32 s ([evidencia](docs/runbooks/medicion-una-corrida-2026-11-24.md)). Las aprobaciones de prod esperan ahora hasta 6 h (antes 60 min, que tiraron dos corridas) | #73, #104 |
| Organización como código | `1-org`, `4-projects` y los módulos `folder`, `iam`, `org-policies`, `project` y `vpc-sc`, con pruebas simuladas y sin desplegar ([ADR 0021](docs/adr/0021-org-y-proyectos-sin-desplegar.md)); runbook para aplicarlos cuando haya organización, nunca ejecutado | #74 a #79, #81 a #83 |
| CIS | Tabla de 75 controles con la numeración cotejada contra la fuente oficial. Auditoría de acceso a datos para todos los servicios, métricas y alertas de auditoría, logs de DNS (spokes y red de simulación), flow logs con muestreo completo y OS Login. Retención con candado en el bucket de logs, **apagada**. Lo que no se cierra, en el [ADR 0022](docs/adr/0022-controles-cis-que-no-se-cierran.md) | #80, #87 a #92, #94, #98, #101 |
| Disponibilidad y DR | [Cálculo de disponibilidad](docs/disponibilidad.md) con los SLA publicados (99.74 %). Rangos de GKE en la subred de prod de us-east4 y clúster de DR de prod, **apagado** (`dr_cluster_enabled`). Herramientas y runbook del simulacro con carga, y el workflow que copia y firma sus imágenes; **nada de esto se ha ejecutado contra GCP** | #95, #96, #99, #102, #106, #108 |
| Respaldos | Módulo `backup-dr` (Backup and DR para Cloud SQL), su API y los permisos del pipeline. **No está conectado** a ninguna raíz ([ADR 0023](docs/adr/0023-backup-and-dr-para-cloud-sql.md), propuesta) | #105 |
| qa | `5-workloads/envs/qa` y el job `workloads-qa`, fuera de `TF_ROOTS` | #97 |
| Imagen e inventario | Escaneo de vulnerabilidades (Trivy) antes de firmar; imagen base de la demo fijada por digest; el inventario compara permisos por recurso, reglas de firewall y objetos de Kubernetes | #100, #103, #114 |
| Pipeline | La alerta de push directo reintenta antes de dar un merge por push directo. El endpoint DNS de los clústeres de prod se puede abrir desde el pipeline (`PROD_DNS_ENDPOINT`), **apagado** | #93, #107 |

Antes del 24 nov: Fase 3 aplicada, probada y apagada en dev (PR #58 a #67);
Cloud Asset Inventory en 0 sin administrar con dev (PR #42 a #48); GitOps
probado en prod (PR #31); prod en dos etapas (PR #28); Binary Authorization,
build firmado y despliegue a dev (22 nov, ADR 0011 a 0014).

## En curso y lo que sigue

**En curso** (pull requests abiertos al escribir esto)

- **El workflow Build está fallando** en el paso "Escanear vulnerabilidades"
  (las tres últimas corridas, 25 nov): Trivy encuentra críticas en la imagen.
  El PR #115 lo corrige con `apk upgrade`.
- Backup and DR conectado a Cloud SQL de prod, apagado (`PROD_BACKUP_DR`): PR #109.
- Estimación de costo con Infracost en cada PR: PR #111.
- Acceso de emergencia a prod (break-glass), ADR 0024 y runbook: PR #112.
- Cierre del ADR 0005 y estado de la Fase 3 en el ADR 0015: PR #113.
- [docs/ENTREGA.md](docs/ENTREGA.md) con el estado medido de los cuatro objetivos: PR #116.

**Lo que sigue**

1. Repetir la ruta de prod con 2 aprobaciones reales de personas distintas a
   quien lanza (la medición del 24 nov usó 1 autoaprobada).
2. Ejecutar el simulacro de DR con carga (hoy tiene bloqueos por resolver).
3. Promover prod por el pipeline con GitOps y probar un cambio de digest.
4. Que el script de inventario lea el tipo de llave y no cuente como sin
   administrar las llaves que administra Google; repetirlo con prod arriba.
5. Darle a la cuenta de plan `redis.instances.getAuthString`: sin eso, encender
   Redis rompe el CI y el drift ([ADR 0017](docs/adr/0017-contrasena-de-redis-en-el-estado.md)).
6. Borrar los 3 restos de la red de prod (Private Service Access).

**Fuera de alcance por ahora (deuda conocida)**

- Security Command Center y VPC Service Controls desplegados (falta organización).
- Balanceador global con Cloud Armor (falta dominio) y HTTPS en el balanceador interno.
- Autenticación del servidor LLM y el rol `owner` personal.
- Protección de la rama `main` y environments con revisores (plan gratuito de GitHub, [ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)).

## Arquitectura en un minuto

```
Internet ──(Cloud Armor + balanceador global: módulo listo, sin desplegar)
                                 │
   Oficinas 192.168.0.0/16 ── HA VPN ── HUB 10.0.0.0/16 (Cloud Router, DNS)
                                          │ peering (no transitivo)
              ┌───────────────────────────┼───────────────────────────┐
        dev 10.10.0.0/20            qa 10.20.0.0/20            prod 10.30.0.0/20
        us-central1                 us-central1                us-central1
        GKE · Cloud SQL · bucket    (solo red)                 GKE · Cloud SQL con HA
        Cloud NAT propio            Cloud NAT propio           réplica en us-east4 10.30.16.0/20
```

- **Hub-and-spoke con VPC peering.** dev, qa y prod no se hablan entre sí ([ADR 0001](docs/adr/0001-peering-vs-ncc.md)).
- **Cloud NAT en cada spoke**, no en el hub ([ADR 0002](docs/adr/0002-nat-por-spoke.md)).
- **Todo privado y cifrado con llaves propias** (CMEK, rotación de 90 días).
- **Solo imágenes firmadas** en GKE y Cloud Run (Binary Authorization).
- **Sin llaves de cuentas de servicio**: el pipeline entra por Workload Identity Federation.

Detalle: [plan de IPs](docs/red/plan-ip.md), [diagrama de red](docs/red/diagrama-red.md) y [avance de red](docs/red/AVANCE.md).

## Estructura del repositorio

```
modules/                   24 módulos reutilizables, sin estado propio
  organización folder  project  iam  org-policies  vpc-sc
  red         network-hub  network-spoke  firewall  dns  hybrid-connectivity  cloud-armor  internal-lb
  seguridad   kms  binary-authorization  artifact-registry
  cómputo     gke  cloud-run  config-sync  llm-server
  datos       cloud-sql  storage  memorystore  filestore  backup-dr
stages/                    raíces desplegables, cada una con su estado
  0-bootstrap/             estado remoto, cuentas del pipeline, WIF      (en local)
  1-org/                   carpetas, grupos, políticas de organización   (solo código, ADR 0021)
  2-security/              llaves, secretos, firma de imágenes           (pipeline: security)
  3-networks/envs/         shared → dev, qa, prod                        (pipeline: shared, dev, qa, prod)
  4-projects/              proyectos por entorno y VPC Service Controls  (solo código, ADR 0021)
  5-workloads/envs/        dev, qa, prod                                 (pipeline: workloads-dev, workloads-qa, workloads-prod)
  6-observability/         logs, alertas, tablero                        (pipeline: observability)
app/demo/                  aplicación de ejemplo que el Build firma y despliega
app/drill/                 herramientas del simulacro de DR con carga
docs/adr/                  decisiones de arquitectura
docs/runbooks/             procedimientos y evidencias de las mediciones
docs/red/                  plan de IPs, diagrama y avance
scripts/                   verificar.sh · demo-build.sh · inventario-activos.sh · simulacro-*
.github/workflows/         ci · apply · build · drift · push-directo · drill-images
.claude/agents/            subagentes del equipo para Claude Code
```

Cada módulo trae su `README.md` (entradas y salidas), un ejemplo en `examples/`
y pruebas en `tests/`.

## Cómo desplegar desde cero

Guía para levantar la plataforma en un proyecto de GCP **nuevo**, en el orden
en que hay que hacerlo. Resumen para la entrega: [docs/ENTREGA.md](docs/ENTREGA.md).

> **Nunca se ha hecho de punta a punta en un proyecto nuevo.** El sandbox se
> armó por partes: primero con estado local y después migrado al bucket
> ([runbook](docs/runbooks/migrar-estado.md)). Esta guía junta ese camino con
> lo que el pipeline hace hoy. Cada tiempo dice si es **medido** (con su
> runbook y su fecha) o **estimado**.

### Tiempos: medido y estimado

| Paso | Cómo | Tiempo | Tipo | Fuente |
|---|---|---|---|---|
| `0-bootstrap`: aplicar, mover su estado y poner las variables | Local | unos 25 min | **Estimado** (lo dice el runbook; nunca se cronometró) | [migrar-estado](docs/runbooks/migrar-estado.md) |
| `2-security` desde cero (KMS, Binary Authorization, repositorios) | Pipeline | sin dato | **No medido**: las llaves de KMS no se pueden borrar, así que nunca se recreó | — |
| `3-networks/shared` (hub) desde cero | Pipeline | sin dato | **No medido**: el hub nunca se destruyó | — |
| `3-networks/dev` desde cero | Pipeline | sin dato | **No medido**. Referencia: la red de qa, mismo módulo, 1 min 36 s | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| `6-observability` desde cero | Pipeline | sin dato | **No medido** | — |
| `5-workloads/dev` (14 recursos: GKE, bucket, cuentas; sin Cloud SQL) | Pipeline | 4 min 34 s a 7 min 36 s (job `workloads-dev`, 3 corridas); 4 min 53 s el 23 nov; el 22 nov la corrida entera tardó 5 min 58 s | **Medido**. Lo que varía es el clúster | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md), [completa, 23 nov](docs/runbooks/medicion-completa-2026-11-23.md), [pipeline, 22 nov](docs/runbooks/medicion-pipeline-2026-11-22.md) |
| Tramo dev + qa hasta pedir la primera aprobación de prod | Pipeline | 7 min 48 s a 10 min 40 s (3 corridas) | **Medido** | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| `5-workloads/dev` con el servidor LLM (18 recursos; sin Cloud SQL) | Pipeline | 8 min 1 s (corrida completa: 9 min 15 s) | **Medido** | [pipeline, 23 nov](docs/runbooks/medicion-pipeline-2026-11-23.md) |
| Cloud SQL de dev desde cero | Pipeline | sin dato | **No medido**. Referencia: el de prod con HA, 3 min 36 s | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| `3-networks/qa` (20 recursos) | Pipeline | 1 min 36 s | **Medido** | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| `5-workloads/qa` | Pipeline | sin dato | **No medido**: existe como código, nunca se ha aplicado | — |
| Red de prod (21 de 24 recursos) | Pipeline | 1 min 8 s | **Medido** (3 recursos ya existían) | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| `5-workloads/prod` (18 recursos: GKE, Cloud SQL con HA, réplica en us-east4) | Pipeline | 11 min 28 s | **Medido** | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| Las dos aprobaciones de prod | Personas | 50 s y 52 s | **Medido**, con 1 sola persona que además lanzó la corrida | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| Build con el clúster sin nodo (construir, firmar, desplegar en dev, publicar paquete) | Pipeline | 4 min 0 s | **Medido** | [pipeline, 23 nov](docs/runbooks/medicion-pipeline-2026-11-23.md) |
| Build con el pod ya corriendo | Pipeline | 51 s a 1 min 9 s (3 corridas) | **Medido** el 23 nov (corridas 45232381706, 45232559246 y 45232735394; sin runbook propio) | `scripts/demo-build.sh` |
| GitOps en prod: del inicio a la app corriendo | Local, no pipeline | unos 10 min | **Medido**, aplicado en local | [GitOps en prod, 23 nov](docs/runbooks/prueba-gitops-prod-2026-11-23.md) |
| **dev + qa + prod en una corrida (73 recursos)** | Pipeline | **22 min 32 s de reloj; 20 min 50 s de máquina** | **Medido**, con los límites de abajo | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| **Todo desde cero en un proyecto nuevo** | Pipeline + local | cerca de 40 min de máquina | **Estimado** en el mismo runbook; solo un proyecto nuevo lo confirma | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |

La medición de 73 recursos **no es un "desde cero"**. Sus cuatro límites:

1. La aprobación se redujo a 1 persona que además lanzó la corrida
   (`PROD_MIN_APPROVALS=1` y `PROD_ALLOW_SELF_APPROVAL=true`). No demuestra el
   flujo con 2 aprobaciones de personas distintas.
2. La red de prod partió de 21 de 24 recursos: Google no suelta la conexión de
   Private Service Access tras borrar Cloud SQL.
3. `0-bootstrap`, KMS, la red del hub y de dev, Cloud SQL de dev y
   observabilidad ya existían.
4. No se desplegó la aplicación.

### 1. Requisitos

**En GCP**

- Un proyecto con **cuenta de facturación** ligada. En el sandbox no hay
  organización ([ADR 0004](docs/adr/0004-modo-sandbox.md)).
- Una persona con rol **`owner`** del proyecto, solo para el primer apply de
  `0-bootstrap`. Después todo entra por Workload Identity Federation, sin
  llaves. Ese `owner` personal es la excepción que reporta el inventario de
  activos.
- Cuotas: el sandbox tiene 12 vCPU en total y 250 GB de SSD por región. dev y
  prod caben juntos; el clúster de DR de prod no cabe con ellos.
- **Sin probar en un proyecto nuevo:** si el primer apply falla porque una API
  base no está habilitada, hay que habilitarla a mano y documentarlo como
  excepción (regla 6).

**En GitHub**

- Permiso para crear variables del repositorio (`gh variable set`).
- Si el repositorio no es este, cambia en `0-bootstrap` `github_repository`,
  `github_repository_id` y `github_repository_owner_id`. Los IDs salen de
  `gh api repos/<dueño>/<repo> -q '.owner.id, .id'`. Revisa también
  `apply_actors`: los usuarios de GitHub que pueden aplicar.

**Herramientas**

| Herramienta | Versión | Para qué |
|---|---|---|
| Terraform | **1.16.5** (la del CI; el código pide `>= 1.9`) | Todo |
| Proveedor `google` | `~> 6.0`, fijado en cada `.terraform.lock.hcl` | Todo |
| tflint | **0.66.0** (la del CI) | `scripts/verificar.sh` |
| checkov | **3.4.3** con Python **3.12** (las del CI) | `scripts/verificar.sh` |
| gcloud | Sin versión fijada (en la máquina del equipo, 592.0.0) | Credenciales y comprobaciones |
| gh | Sin versión fijada (en la máquina del equipo, 2.61.0) | Variables y workflows |
| kubectl | Sin versión fijada (en la máquina del equipo, 1.32.2) | Solo para revisar el clúster de dev |

Docker, oras y Trivy solo corren dentro del workflow Build: no hacen falta en
local.

### 2. `0-bootstrap`, en local y una sola vez

Crea el bucket de estado con CMEK, las cuentas del pipeline (plan, apply,
build y deploy) sin llaves y Workload Identity Federation limitada al repo.
**Es permanente: no se destruye** ([ADR 0006](docs/adr/0006-bootstrap-permanente-y-wif.md)).
Las llaves de KMS no se pueden borrar y un pool de WIF borrado bloquea su
nombre 30 días; por eso la llave y el bucket tienen `prevent_destroy`.

El procedimiento completo está en el
[runbook de migrar el estado](docs/runbooks/migrar-estado.md). En un proyecto
nuevo solo aplican sus pasos 0, 1, 3, 8 y 9. Los pasos 2, 4, 5 y 7 movían
estados locales que existían en el sandbox. El valor de `TF_ROOTS` de su paso 8
es viejo: usa el del paso 5 de esta guía.

1. Credenciales: `gcloud auth application-default login`.
2. Copia `stages/0-bootstrap/terraform.tfvars.example` como
   `terraform.tfvars` y llena `project_id` y `cost_center`. Ese archivo no se
   versiona.
3. **Antes del primer `init`, quita `stages/0-bootstrap/backend.tf`.** El del
   repositorio apunta al bucket del sandbox; el bucket del proyecto nuevo
   todavía no existe. El primer apply va con estado local.
4. Aplica:

```bash
terraform -chdir=stages/0-bootstrap init
```

```bash
terraform -chdir=stages/0-bootstrap apply
```

Si falla con "Permission denied on Cloud KMS key" al crear el bucket, es la
propagación de IAM: espera 1 o 2 minutos y repite el mismo `apply`.

5. Mueve su estado al bucket que acaba de crear: copia `backend.tf.example`
   como `backend.tf`, pon el nombre del bucket (salida `state_bucket`) y corre
   `terraform -chdir=stages/0-bootstrap init -migrate-state`. Ese `backend.tf`
   sí se sube al repositorio, por pull request.

**Cambios posteriores a `0-bootstrap` también van en local.** Esta raíz no
está en `TF_ROOTS` ni en las rutas del workflow Apply. Por ejemplo, los
permisos de Backup and DR (`stages/0-bootstrap/backup-dr.tf`) hay que
aplicarlos en local **antes** de fusionar lo que los use.

### 3. Variables del repositorio

Ninguna es secreta: son nombres e IDs. Los workflows no usan secretos de
GitHub. Aquí van los nombres; los valores salen de las salidas de Terraform.

| Variable | Valor | Cuándo |
|---|---|---|
| `TF_STATE_BUCKET` | Salida `state_bucket` de `0-bootstrap` | Después de `0-bootstrap` |
| `GCP_WIF_PROVIDER` | Salida `workload_identity_provider` | Después de `0-bootstrap` |
| `GCP_PLAN_SA` | Salida `plan_service_account` | Después de `0-bootstrap` |
| `GCP_APPLY_SA` | Salida `apply_service_account` | Después de `0-bootstrap` |
| `GCP_BUILD_SA` | Salida `build_service_account` | Después de `0-bootstrap` |
| `GCP_DEPLOY_SA` | Salida `deploy_service_account` | Después de `0-bootstrap` |
| `GCP_PROJECT_ID` | `<id-del-proyecto>` | Después de `0-bootstrap` |
| `COST_CENTER` | `<centro-de-costo>` | Después de `0-bootstrap` |
| `PROD_APPROVERS` | `<usuario1>,<usuario2>,…` (usuarios de GitHub) | Antes de encender prod |
| `NOTIFICATION_EMAIL` | `<correo-del-equipo>`. **Ponla aunque sea provisional:** sin definir, los workflows pasan una cadena vacía y la validación de `6-observability` solo acepta `null` o un correo, así que su plan fallaría (deducido del código, sin probar; en el sandbox está definida) | Antes de agregar `observability` |
| `TF_ROOTS` | Lista JSON de raíces (ver el paso 5) | Antes de encender el pipeline |
| `PIPELINE_ENABLED` | `true` | Al final: enciende el pipeline |
| `IMAGE_REPOSITORY` | Salida `image_repository_url` de `2-security` | Después de `2-security`, antes del Build |
| `BINAUTHZ_ATTESTOR` | Salida `binauthz_attestor_id` | Después de `2-security`, antes del Build |
| `BINAUTHZ_KEY_VERSION` | Salida `binauthz_signing_key_version` | Después de `2-security`, antes del Build |
| `CONFIG_REPOSITORY` | Salida `config_repository_url` | Después de `2-security`, antes del Build |

Cuatro variables más **solo existen durante una medición o un simulacro** en
el sandbox, y se borran al terminar:

| Variable | Qué hace |
|---|---|
| `PROD_MIN_APPROVALS` | Baja las aprobaciones de prod (por defecto 2) |
| `PROD_ALLOW_SELF_APPROVAL` | `true` deja aprobar a quien lanzó la corrida |
| `PROD_SQL_NAME_SUFFIX` | Sufijo del nombre de Cloud SQL de prod: un nombre borrado queda bloqueado unos 7 días |
| `PROD_DNS_ENDPOINT` | `true` abre el endpoint DNS (con IAM) de los clústeres de prod ([ADR 0013](docs/adr/0013-despliegue-por-endpoint-dns.md)) |

Ejemplo, con el valor saliendo directo de Terraform:

```bash
gh variable set GCP_APPLY_SA --body "$(terraform -chdir=stages/0-bootstrap output -raw apply_service_account)"
```

### 4. Orden de las raíces y qué va por dónde

| Raíz | Carpeta | Cómo se aplica |
|---|---|---|
| `0-bootstrap` | `stages/0-bootstrap` | **Local**, una persona con `owner` |
| `security` | `stages/2-security` | Pipeline |
| `observability` | `stages/6-observability` | Pipeline (lee las llaves de `security`) |
| `shared` | `stages/3-networks/envs/shared` | Pipeline |
| `dev`, `qa`, `prod` | `stages/3-networks/envs/<entorno>` | Pipeline (leen `shared`) |
| `workloads-dev`, `workloads-qa`, `workloads-prod` | `stages/5-workloads/envs/<entorno>` | Pipeline (leen su red y `security`) |
| `1-org`, `4-projects` | `stages/1-org`, `stages/4-projects` | **Ninguno.** Solo código ([ADR 0021](docs/adr/0021-org-y-proyectos-sin-desplegar.md)) |

El workflow Apply las recorre en este orden; cada job espera al anterior y se
salta si su raíz no está en `TF_ROOTS`:

```
security ─┬─ observability
          └─ shared → dev → workloads-dev → qa → workloads-qa
               → red de prod (plan → aprobación → apply)
               → workloads-prod (plan → aprobación → apply)
```

**En local solo van** `0-bootstrap`, los `plan` de revisión y la limpieza del
sandbox (por ejemplo, destruir prod). Nada se aplica a mano en qa ni en prod.

**`1-org` y `4-projects` existen solo como código** con pruebas simuladas.
Necesitan una organización de GCP, que no hay; no están en `TF_ROOTS` ni en
ningún workflow. Si algún día hay organización, el procedimiento (nunca
ejecutado) es [aplicar-org-y-proyectos](docs/runbooks/aplicar-org-y-proyectos.md).

### 5. Encender el pipeline y crecer `TF_ROOTS`

**`TF_ROOTS` sin definir vale `["shared","dev"]`**, sin `security`. Las redes
no leen `security`, así que esa corrida pasaría, pero no crearía las llaves de
KMS, y después `observability` y `workloads-*` fallarían al leerlas.
Defínela siempre de forma explícita.

En un proyecto nuevo, los planes del CI de una raíz fallan mientras no exista
el estado de la raíz de la que lee. Por eso conviene crecer la lista por
tandas y lanzar el Apply a mano (`gh workflow run apply.yml`) en cada una. Es
lo que se deduce de los workflows; **no se ha probado en un proyecto nuevo**.

| Tanda | `TF_ROOTS` | Qué crea |
|---|---|---|
| 1 | `["security"]` | Llaves KMS por entorno, secreto vacío de la VPN, Binary Authorization y los repositorios de imágenes y de configuración |
| 2 | Se agregan `"observability"`, `"shared"` y `"dev"` | Logs centrales con CMEK y alertas; hub; red de dev |
| 3 | Se agrega `"workloads-dev"` | GKE Autopilot, Cloud SQL, bucket y cuentas de dev |
| 4 (opcional, cuesta) | Se agregan `"qa"` y `"workloads-qa"` | Red y cómputo de qa |
| 5 (cuesta) | Se agregan `"prod"` y `"workloads-prod"` | Red de prod; luego GKE, Cloud SQL con HA y réplica en us-east4 |

Lo de siempre en el sandbox: `["security","observability","shared","dev","workloads-dev"]`.

Después de la tanda 1 se ponen las cuatro variables del Build (paso 3).

Para `2-security` y `6-observability` hay detalles propios en
[ADR 0008](docs/adr/0008-llaves-y-secretos.md) y
[ADR 0010](docs/adr/0010-observabilidad.md). Para planear `2-security` en local
hace falta `USER_PROJECT_OVERRIDE=true GOOGLE_BILLING_PROJECT=<proyecto>`.
Para conectar la VPN real, el secreto se carga con el
[runbook del secreto de la VPN](docs/runbooks/cargar-secreto-vpn.md).

### 6. Encender prod

1. Agrega `"prod"` y `"workloads-prod"` a `TF_ROOTS` y pon `PROD_APPROVERS`.
2. Lanza el Apply. Prod va en **dos etapas** en la misma corrida: red, y luego
   cómputo y datos. Cada una tiene su plan y su aprobación
   ([ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)).
3. Cada etapa abre un issue. Se aprueba comentando `approve`. Hacen falta 2
   aprobaciones de `PROD_APPROVERS` por etapa, y quien lanzó la corrida no
   cuenta: **desde cero son 4 aprobaciones de dos personas distintas a quien
   lanza.** Ese flujo completo **no se ha probado**; la medición del 24 nov
   usó 1 aprobación autoaprobada.
4. Una etapa sin cambios no pide aprobación.
5. El issue caduca a las **6 horas** y cancela el resto de la corrida. Hasta
   el 24 nov eran 60 minutos y así se cayeron dos corridas.

Para quitar prod del sandbox, en local: aplicar `5-workloads/envs/prod` con
`deletion_protection=false` (el pipeline lo crea protegido), destruirlo y
luego destruir `3-networks/envs/prod`. Quedan 3 restos de la red (VPC vacía,
rango y conexión de Private Service Access) que Google no suelta. Detalle en la
[limpieza del 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md#limpieza).

**Interruptores de prod**, en `stages/5-workloads/envs/prod/variables.tf`,
cada uno por pull request:

| Variable | Por defecto | Qué hace |
|---|---|---|
| `gitops_package_digest` | `null` | Digest del paquete de manifiestos que Config Sync aplica en prod |
| `dr_cluster_enabled` | `false` | Clúster de DR en us-east4. No cabe en la cuota junto con dev y el clúster principal |

Los interruptores de dev están en [Interruptores de dev](#interruptores-de-dev).

### 7. Build y GitOps

- **Build** (`build.yml`) corre al cambiar `app/**` o a mano. Construye la
  imagen de `app/demo`, la sube, la escanea, firma el digest para Binary
  Authorization, la despliega en dev por el endpoint DNS de GKE y publica el
  paquete de manifiestos para prod
  ([ADR 0012](docs/adr/0012-artifact-registry-y-build.md),
  [ADR 0013](docs/adr/0013-despliegue-por-endpoint-dns.md)). Necesita las
  cuatro variables de `2-security`. `scripts/demo-build.sh` lo lanza y lo
  sigue.
- **Prod no se despliega desde el Build.** Promover a prod es un pull request
  que pone el digest publicado en `gitops_package_digest`. Config Sync lo jala
  y Binary Authorization bloquea cualquier imagen sin firma
  ([ADR 0014](docs/adr/0014-gitops-para-prod.md)). **Probado solo en local**
  el 23 nov ([evidencia](docs/runbooks/prueba-gitops-prod-2026-11-23.md));
  nunca se ha promovido por el pipeline.
- **Imágenes del simulacro** (`drill-images.yml`), solo a mano: copia y firma
  las imágenes que usa el [simulacro de DR con carga](docs/runbooks/simulacro-dr-con-carga.md).
  Ese simulacro **nunca se ha ejecutado**.

## Probar sin tocar GCP

No hace falta cuenta ni credenciales: las pruebas usan un proveedor simulado.

Requisitos: Terraform `>= 1.9`, `tflint` y `checkov`.

Todo (formato, validación, pruebas, tflint y checkov; tarda cerca de 1 min 30 s):

```bash
./scripts/verificar.sh
```

Solo las pruebas:

```bash
./scripts/verificar.sh test
```

Solo formato, tflint y checkov:

```bash
./scripts/verificar.sh lint
```

Las pruebas de un solo módulo o de una raíz:

```bash
cd modules/memorystore && terraform init -backend=false && terraform test
```

```bash
cd stages/5-workloads/envs/dev && terraform init -backend=false && terraform test
```

Con el detalle de cada prueba:

```bash
terraform test -verbose
```

## Probar contra el sandbox

Hace falta acceso al proyecto y sesión iniciada en `gcloud` y `gh`.
**`plan` solo lee. `apply` y `destroy` no se corren a mano en qa ni en prod:
van por pull request.**

### Ver el plan de una raíz

1. Copia `terraform.tfvars.example` como `terraform.tfvars` en la raíz y llena
   `state_bucket` y `cost_center`. Ese archivo no se versiona.
2. Inicializa con el bucket de estado (salida `state_bucket` de `0-bootstrap`):

```bash
cd stages/5-workloads/envs/dev && terraform init -backend-config="bucket=<bucket-de-estado>"
```

3. Planea. Si no hubo cambios debe decir "No changes":

```bash
terraform plan
```

`2-security` necesita dos variables de entorno más para planear en local:

```bash
USER_PROJECT_OVERRIDE=true GOOGLE_BILLING_PROJECT=<proyecto> terraform plan
```

### Construir, firmar y desplegar la imagen demo

Lanza el workflow Build real y lo sigue hasta el final. **No es un simulacro**:
despliega en dev y deja el pod `demo` encendido.

```bash
./scripts/demo-build.sh
```

Tres corridas seguidas, con tiempos por job:

```bash
./scripts/demo-build.sh 3
```

### Inventario de activos (objetivo 2)

Compara lo que existe en el proyecto contra el estado de Terraform. Solo lee y
no imprime el ID del proyecto.

```bash
./scripts/inventario-activos.sh
```

Con `--estricto` sale con 1 si queda algo sin administrar:

```bash
./scripts/inventario-activos.sh --estricto
```

### Entrar al clúster de dev

El plano de control está cerrado a internet. Para usar `kubectl` hay que abrir
tu IP (`/32`) de forma temporal con `master_authorized_cidrs`; el procedimiento
está en la [prueba de Binary Authorization](docs/runbooks/prueba-binary-authorization-2026-11-22.md).

```bash
gcloud container clusters get-credentials bnt-dev-app-gke --region us-central1
```

Ver el pod de la demo:

```bash
kubectl -n app get pods
```

Apagarlo para no gastar (el siguiente Build lo vuelve a encender):

```bash
kubectl -n app scale deployment/demo --replicas=0
```

### Ver qué hizo el pipeline

```bash
gh run list --branch main --limit 10
```

```bash
gh run view <id-de-la-corrida>
```

## Pipeline de CI/CD

| Workflow | Cuándo corre | Qué hace |
|---|---|---|
| **CI** | En cada pull request | `verificar.sh` y comenta el plan de cada raíz |
| **Apply** | Al fusionar a `main` (cambios en `stages/2-security`, `3-networks`, `5-workloads`, `6-observability` o `modules/`) o a mano | Aplica `security` → `observability` y `shared` → `dev` → `workloads-dev` → `qa` → `workloads-qa` → prod en dos etapas, con aprobación |
| **Build** | Al cambiar `app/**` o a mano | Construye, sube, escanea con Trivy (falla con críticas), firma por digest, despliega en dev y publica el paquete de GitOps. **Hoy falla en el escaneo** (PR #115 abierto) |
| **Drift** | Diario, 7:00 de Ciudad de México | Planea las raíces y avisa si algo cambió fuera de Terraform |
| **Push directo a main** | En cada push a `main` | Alerta si alguien se saltó el pull request; reintenta antes de dar un merge por push directo |
| **Imágenes del simulacro** (`drill-images.yml`) | Solo a mano | Copia a Artifact Registry las imágenes públicas del simulacro de DR con carga y las firma. Nunca se ha usado en un simulacro |

La estimación de costo con Infracost (§3.6) no está: es el PR #111, abierto.

- Qué raíces recorre lo decide la variable del repositorio `TF_ROOTS`. Hoy:
  `["security","observability","shared","dev","workloads-dev"]`. qa y prod
  solo se encienden para una medición.
- Prod pide 2 aprobaciones por etapa. El repositorio es privado en plan
  gratuito, sin protección de rama ni environments: la aprobación se hace con
  un issue ([ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)).
- **Promover a prod** es un pull request que pone un digest en
  `gitops_package_digest` ([ADR 0014](docs/adr/0014-gitops-para-prod.md)).

Tiempos medidos:

| Qué | Tiempo | Evidencia |
|---|---|---|
| Build completo con el pod ya corriendo | 51 s a 1 min 9 s (3 corridas) | corridas del 23 nov |
| Recrear el cómputo de dev (18 recursos) | 9 min 15 s | [medición del 23 nov](docs/runbooks/medicion-pipeline-2026-11-23.md) |
| dev + qa + prod (73 recursos), prod en local | 20 min 21 s | [medición completa, 23 nov](docs/runbooks/medicion-completa-2026-11-23.md) |
| dev + qa + prod (73 recursos) en una corrida del pipeline | 22 min 32 s de reloj (20 min 50 s de máquina), con los límites de [Tiempos](#tiempos-medido-y-estimado) | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |

## Interruptores de dev

Lo que cuesta mientras existe está **apagado por defecto**. Se enciende o se
apaga con un pull request que cambie el valor en
`stages/5-workloads/envs/dev/variables.tf`; el pipeline crea o borra el recurso.

| Variable | Qué enciende | Estado | Costo |
|---|---|---|---|
| `llm_server_enabled` | VM privada con Ollama | Apagado. Probado el 23 nov | Cerca de 0.13 USD por hora |
| `redis_enabled` | Memorystore (Redis) privado con TLS y contraseña | Apagado. **Aplicado, probado y apagado** en dev (PR #58 y #59): crear 4 min 5 s; TLS y contraseña obligatorios ([ADR 0017](docs/adr/0017-contrasena-de-redis-en-el-estado.md)). Encenderlo rompe el CI y el drift hasta dar a la cuenta de plan `redis.instances.getAuthString` | Estimado, sin verificar: 0.05 USD por hora |
| `run_image_digest` | Cloud Run interno con la imagen demo firmada (`null` = apagado) | Apagado. **Aplicado, probado y apagado** en dev (PR #60, #64 y #67): crear 11 s; 200 con token, 403 sin token ([ADR 0018](docs/adr/0018-alcance-de-la-fase-3.md)) | Escala a cero |
| `ilb_enabled` | Balanceador interno delante de Cloud Run (exige `run_image_digest`) | Apagado. **Aplicado, probado y apagado** en dev (PR #65 y #67): 200 con token por la IP privada. Solo HTTP ([ADR 0018](docs/adr/0018-alcance-de-la-fase-3.md)) | Sin estimar |

Lo demás de la Fase 3: **Filestore** queda como módulo sin desplegar
([ADR 0019](docs/adr/0019-filestore-sin-desplegar.md)) y **no se construye un
MIG** ([ADR 0020](docs/adr/0020-mig-no-se-construye.md)).

Límites del sandbox (fijos): 12 vCPU en total y 250 GB de SSD por región.

## Documentación

**Decisiones (ADR).** Índice completo en [docs/adr/](docs/adr/README.md).

| Tema | ADR |
|---|---|
| Red | [0001](docs/adr/0001-peering-vs-ncc.md) hub-and-spoke · [0002](docs/adr/0002-nat-por-spoke.md) NAT por spoke · [0003](docs/adr/0003-rangos-reservados.md) rangos · [0016](docs/adr/0016-borrar-la-red-default.md) red `default` |
| Sandbox y pipeline | [0004](docs/adr/0004-modo-sandbox.md) modo sandbox · [0006](docs/adr/0006-bootstrap-permanente-y-wif.md) bootstrap y WIF · [0007](docs/adr/0007-pipeline-sin-github-pro.md) pipeline sin GitHub Pro |
| Llaves y secretos | [0008](docs/adr/0008-llaves-y-secretos.md) CMEK · [0005](docs/adr/0005-secreto-vpn-en-estado.md) clave de la VPN · [0017](docs/adr/0017-contrasena-de-redis-en-el-estado.md) contraseña de Redis |
| Cómputo y datos | [0009](docs/adr/0009-computo-y-datos.md) GKE y Cloud SQL · [0015](docs/adr/0015-servidor-llm.md) servidor LLM · [0018](docs/adr/0018-alcance-de-la-fase-3.md) alcance de la Fase 3 · [0019](docs/adr/0019-filestore-sin-desplegar.md) Filestore · [0020](docs/adr/0020-mig-no-se-construye.md) MIG |
| Imágenes y despliegue | [0011](docs/adr/0011-binary-authorization.md) firma · [0012](docs/adr/0012-artifact-registry-y-build.md) build · [0013](docs/adr/0013-despliegue-por-endpoint-dns.md) despliegue a dev · [0014](docs/adr/0014-gitops-para-prod.md) GitOps para prod |
| Operación | [0010](docs/adr/0010-observabilidad.md) observabilidad · [0022](docs/adr/0022-controles-cis-que-no-se-cierran.md) controles CIS que no se cierran · [0023](docs/adr/0023-backup-and-dr-para-cloud-sql.md) Backup and DR (propuesta) |
| Organización | [0021](docs/adr/0021-org-y-proyectos-sin-desplegar.md) `1-org` y `4-projects` sin desplegar |

**Procedimientos**

- [Migrar el estado y encender el pipeline](docs/runbooks/migrar-estado.md)
- [Cargar el secreto de la VPN](docs/runbooks/cargar-secreto-vpn.md)
- [Conmutación a DR](docs/runbooks/conmutacion-dr.md)
- [Rotar la llave de firma](docs/runbooks/rotar-llave-firma.md) (sin ensayar de punta a punta)
- [Simulacro de DR con carga](docs/runbooks/simulacro-dr-con-carga.md) (nunca ejecutado)
- [Aplicar `1-org` y `4-projects`](docs/runbooks/aplicar-org-y-proyectos.md) (nunca ejecutado: falta organización)

**Evidencias**

- [Simulacro de DR, 22 nov](docs/runbooks/simulacro-dr-2026-11-22.md)
- [Prueba de Binary Authorization, 22 nov](docs/runbooks/prueba-binary-authorization-2026-11-22.md)
- [Prueba de GitOps en prod, 23 nov](docs/runbooks/prueba-gitops-prod-2026-11-23.md)
- Mediciones del pipeline: [22 nov](docs/runbooks/medicion-pipeline-2026-11-22.md), [23 nov](docs/runbooks/medicion-pipeline-2026-11-23.md), [completa, 23 nov](docs/runbooks/medicion-completa-2026-11-23.md) y [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) (con su [carpeta de evidencia](docs/runbooks/evidencia-2026-11-24/))
- [Inventario de activos, 23 y 24 nov](docs/runbooks/inventario-activos-2026-11-23.md)
- [Cálculo de disponibilidad](docs/disponibilidad.md) y [controles CIS](docs/cis/controles.md)

## Reglas no negociables

1. Ninguna VM con IP pública.
2. Ninguna llave de cuenta de servicio (`.json`).
3. Ninguna base de datos con IP pública.
4. Todo recurso de datos cifrado con CMEK.
5. Solo `us-central1` y `us-east4`.
6. Nada se crea desde la consola. Las excepciones se documentan en un ADR.

Para contribuir: una rama por cambio (`feat/…`, `fix/…`, `docs/…`), nunca
directo a `main`, y `./scripts/verificar.sh` en verde antes del pull request.

## Equipo

| Rol | Integrante |
|---|---|
| Líder de proyecto · Ingeniero de IaC | Marcelo Cárdenas Leal |
| Arquitecto cloud · Ingeniero de IaC | Fernando Rentería Saldaña |
| Ingeniero de redes | Guillermo Montemayor Marroquín |
| Ingeniero de seguridad | Danny Xiao Yong Wu |
| Contraparte | Banorte (socio formador) |
