# Entrega: estado de los cuatro objetivos del reto

Corte del 26 de noviembre de 2026, ~10:15 UTC, sobre `origin/main` (commit `e163cb7`, merge del PR #169). El corte anterior fue sobre `95fcd32` (PR #148); lo nuevo de la noche del 26 nov (07:20 a 10:10) sale de [ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md) y [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md). Todas las cifras salen de un runbook, un ADR o un documento de este repositorio, enlazado en cada fila. Las horas están en UTC.

Cómo leer las tablas:

| Marca | Significado |
|---|---|
| **MEDIDO** | Se corrió en el proyecto sandbox y se registró la evidencia que se enlaza |
| **ESTIMADO** | Cuenta o suposición sin corrida que la respalde |
| **CÁLCULO** | Aritmética sobre cifras publicadas por Google (SLA). No es una medición |
| **PENDIENTE DE MEDIR** | Sigue sin dato después del levantamiento de prod del 25-26 nov |
| **NO CUMPLIDO** | Lo que falta para dar el objetivo por cumplido, y por qué |

Todo lo medido es del **sandbox**: un solo proyecto de GCP, sin organización ([ADR 0004](adr/0004-modo-sandbox.md)). Prod no está encendido de forma permanente: se levanta para medir y después se destruye ([ADR 0009](adr/0009-computo-y-datos.md)).

El cotejo punto por punto contra el PDF del reto está en «Especificación contra entrega». El servidor LLM privado, que no es parte de lo calificado, va aparte en «Diferenciador».

## Resumen

| # | Objetivo | Veredicto |
|---|---|---|
| 1 | Desplegar desde cero en menos de 90 min con un solo pipeline | **Parcial.** 22 min 32 s medidos, pero sin partir de cero en todo, con la aprobación reducida a una persona y sin la aplicación |
| 2 | Cero recursos manuales, verificado con Cloud Asset Inventory | **Parcial.** Con el script arreglado (PR #168), en dev el 26 nov: **0 activos sin administrar** y 1 objeto de Kubernetes sin Terraform (la ServiceAccount `app/app`, que crea con `kubectl` el script del LLM). Con prod arriba se midió antes del arreglo (45 "sin administrar", ninguno a mano) y no se ha vuelto a medir. Solo vale en el sandbox |
| 3 | 99.9 %, RPO ≤ 15 min, RTO ≤ 4 h | **No cumplido en disponibilidad.** El cálculo con SLA da 99.74 %. El RTO sí se midió con carga (87.7 s la aplicación, 93.6 s los datos, 26 nov). El RPO con carga salió **no válido** por cómo se simuló el corte |
| 4 | CIS sin hallazgos críticos en Security Command Center | **No medible en el sandbox.** Security Command Center exige organización. Solo hay análisis estático y checkov |

## Objetivo 1: desde cero en menos de 90 minutos con un solo pipeline

| Tipo | Dato | Fecha y evidencia |
|---|---|---|
| **MEDIDO** | dev, qa y prod en **una sola corrida** del workflow Apply: **73 recursos en 22 min 32 s de reloj** (20 min 50 s de máquina y 1 min 42 s de espera a las 2 aprobaciones). Los 12 jobs terminaron en `success` | 24 nov 2026, 06:21:03 a 06:43:35, corrida [45339795988](https://github.com/dannywu1101/RetoBanorteTerraform/actions/runs/45339795988). [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md) |
| **MEDIDO** | Desglose: dev 14, qa 20, red de prod 21, cómputo y datos de prod 18. El job más largo es `workloads-prod-apply` con 11 min 28 s (clúster GKE 7 min 55 s, réplica 7 min 31 s, Cloud SQL con HA 3 min 36 s) | igual |
| **MEDIDO** | Después de la corrida, `terraform plan` dio "No changes" en las 9 raíces | igual, y [evidencia-2026-11-24/plan-9-raices.txt](runbooks/evidencia-2026-11-24/plan-9-raices.txt) |
| **MEDIDO** (anteriores) | 73 recursos en 20 min 21 s con prod aplicado en local | 23 nov 2026. [medicion-completa-2026-11-23.md](runbooks/medicion-completa-2026-11-23.md) |
| **MEDIDO** (anteriores) | Cómputo de dev recreado por el pipeline en 9 min 15 s (18 recursos) | 23 nov 2026. [medicion-pipeline-2026-11-23.md](runbooks/medicion-pipeline-2026-11-23.md) |
| **MEDIDO** (anteriores) | Prod (42 recursos) levantado con Terraform en local en 15 min | 22 nov 2026. [simulacro-dr-2026-11-22.md](runbooks/simulacro-dr-2026-11-22.md) |
| **ESTIMADO** | Cerca de **40 min de máquina** para todo desde cero: lo medido (20 min 50 s), más el CI (~3 min), el Build (~4 min) y unos 10 min de lo que no partió de cero | [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md), sección "Límites". Solo un proyecto nuevo lo confirma |
| **NO CUMPLIDO** | No partió de cero en todo: `0-bootstrap`, las llaves de KMS (`2-security`), la red del hub, la red de dev, Cloud SQL de dev y `6-observability` ya existían. Las llaves de KMS no se pueden borrar | igual |
| **NO CUMPLIDO** | La red de prod partió de 21 de sus 24 recursos: Google no suelta la conexión de Private Service Access | igual |
| **NO CUMPLIDO** | La aprobación de prod se **redujo a 1 persona**, la misma que lanzó la corrida (`PROD_MIN_APPROVALS=1`, `PROD_ALLOW_SELF_APPROVAL=true`). No prueba el flujo normal: 2 aprobaciones por etapa, de personas distintas a quien lanza | [ADR 0007](adr/0007-pipeline-sin-github-pro.md), sección "Excepción para mediciones en el sandbox" |
| **NO CUMPLIDO** | La aplicación no se desplegó en esa corrida. Infraestructura y aplicación son dos workflows (Apply y Build), no "un solo pipeline" | [medicion-pipeline-2026-11-23.md](runbooks/medicion-pipeline-2026-11-23.md), tabla de límites |
| Nota | Dos intentos anteriores (corridas 45318208122 y 45329620956) se cancelaron porque la aprobación caducaba a los 60 min. Desde el PR #104 la espera máxima es de 6 h | [ADR 0007](adr/0007-pipeline-sin-github-pro.md), deuda 5 |

**Levantamiento del 25-26 nov 2026 (MEDIDO)** ([levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md))

| Tipo | Dato |
|---|---|
| **MEDIDO** | Prod por el pipeline en dos corridas: red 22 recursos en 1 min 9 s; cómputo y datos 19 en 11 min 21 s; clúster de DR + GitOps 14 en 5 min 5 s. Aprobación reducida a 1 persona, como el 24 nov |
| **MEDIDO** | **GitOps promovido por el pipeline** (PR #125 con el digest en `gitops_package_digest`, aprobación en el issue #128): paquete aplicado sin errores e imagen sin firma bloqueada por Binary Authorization (por etiqueta y por digest). El tiempo de esa primera sincronización no vale: quedó 1 h bloqueada por cuota de SSD |
| **MEDIDO** | **Cambio de digest** (PR #129): Apply de 18 s y **37 s** desde el fin del Apply hasta el pod nuevo listo |

**PENDIENTE DE MEDIR**

- La ruta de prod con las 4 aprobaciones de personas distintas a quien lanza.

## Objetivo 2: cero recursos manuales, verificado con Cloud Asset Inventory

| Tipo | Dato | Fecha y evidencia |
|---|---|---|
| **MEDIDO** | Primera medición, solo con dev: 1228 activos y **91 sin administrar** (red `default` de Google y la cuenta por defecto de Compute Engine) | 23 nov 2026. [inventario-activos-2026-11-23.md](runbooks/inventario-activos-2026-11-23.md) |
| **MEDIDO** | Se borró la red `default` (excepción a "nada a mano", [ADR 0016](adr/0016-borrar-la-red-default.md)) y Terraform deshabilitó la cuenta por defecto (PR #47). Resultado: de 91 a 1 y luego a **0 sin administrar** (1144 activos) | 23 nov 2026. igual, sección "Actualización del mismo día" |
| **MEDIDO** | **Con qa y prod desplegados:** 1973 activos, 297 recursos en el estado de 9 raíces, 131 administrados, 1275 objetos de Kubernetes, 567 derivados y **0 sin administrar**. Permisos de proyecto: 60 de 60 del estado coinciden | 24 nov 2026, 06:44:47 a 06:45:44. [evidencia-2026-11-24/inventario-activos-con-prod.txt](runbooks/evidencia-2026-11-24/inventario-activos-con-prod.txt), [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md) |
| **MEDIDO** | **Corrida ampliada, solo en dev** (script del PR #103: también compara permisos por recurso, reglas de firewall y objetos de Kubernetes): **7 activos sin administrar**, todos de tipo `iam.googleapis.com/ServiceAccountKey` (uno por cuenta del pipeline y de la aplicación). Permisos por recurso: 0 sin administrar. Reglas de firewall: 0. Objetos de Kubernetes: 0 | 24 nov 2026. [evidencia-2026-11-24/inventario-activos-dev-ampliado.txt](runbooks/evidencia-2026-11-24/inventario-activos-dev-ampliado.txt) |
| **MEDIDO** | Fuera del estado, en permisos de proyecto: 18 de agentes de servicio de Google y el rol `owner` de una persona. 33 APIs están encendidas fuera de Terraform | igual |
| **MEDIDO** | Tipo de las 7 llaves de la corrida ampliada: las 7 son `SYSTEM_MANAGED`, llaves que Google administra para cada cuenta de servicio. Llaves `USER_MANAGED` (creadas por usuarios): **0**. No incumplen la regla 2. El error es del script, que no distingue `keyType` y las cuenta como "sin administrar". Quitando esas 7, la corrida ampliada queda en 0 sin administrar | 25 nov 2026, solo lectura: `gcloud iam service-accounts keys list --managed-by=user` y `--managed-by=system` sobre todas las cuentas del proyecto. Medido por el coordinador del equipo; la salida no está guardada en el repo |
| **MEDIDO** | **Inventario ampliado con prod desplegado** (dos clústeres de prod): 2159 activos, 314 recursos en el estado; permisos de proyecto 65 de 65; **permisos por recurso 0 sin administrar; reglas de firewall 0 sin administrar**. El script reporta 45 "sin administrar", ninguno creado a mano: 7 llaves `SYSTEM_MANAGED`, 8 métricas de logs creadas por Terraform, 4 funciones de fleet de GKE y 26 objetos que instala Config Sync (huecos del script) | 26 nov 2026, 01:36 a 01:40. [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), [evidencia-2026-11-26/inventario-activos-con-prod.txt](runbooks/evidencia-2026-11-26/inventario-activos-con-prod.txt) |
| **MEDIDO** | **Script arreglado** (PR #168, 31 pruebas en `scripts/test_inventario_activos.py`): grupo nuevo "administrado por Google" (llaves `SYSTEM_MANAGED`, funciones de fleet, objetos que instala GKE o Config Sync) que no cuenta como sin administrar, y métricas de logs emparejadas con el estado. **Corrida en dev** con el script nuevo: 1256 activos, 265 recursos en el estado, **0 activos sin administrar**, permisos por recurso 0, reglas de firewall 0 y **1 objeto de Kubernetes** sin administrar: la ServiceAccount `app/app`, creada con `kubectl` por `scripts/llm-explicar-plan.sh` (no por Terraform). Antes del arreglo, en dev: 18. Lo de fleet y Config Sync solo está probado con pruebas (en dev no hay fleet ni Config Sync); con prod arriba no se ha vuelto a medir | 26 nov 2026, 113 s. [evidencia-2026-11-26/inventario-activos-dev.txt](runbooks/evidencia-2026-11-26/inventario-activos-dev.txt), [ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md), [inventario-activos-2026-11-23.md](runbooks/inventario-activos-2026-11-23.md), "Actualización del 26 nov" |
| **NO CUMPLIDO** | Sigue sin compararse: peerings, Cloud NAT, la base y el usuario de Cloud SQL, las identidades de agentes, la configuración de auditoría y quién habilitó cada API (hacen falta los logs de auditoría) | [inventario-activos-2026-11-23.md](runbooks/inventario-activos-2026-11-23.md), "Actualización del 24 de noviembre" |
| **NO CUMPLIDO** | El rol `owner` de una persona contradice "permisos a grupos, nunca a personas". Sin organización no hay grupos. Se queda, con una alerta cada vez que se usa | [ADR 0025](adr/0025-owner-personal-con-alerta.md) |
| **NO CUMPLIDO** | El objetivo habla de **producción**. El 0 vale solo para el sandbox y solo para lo que el script compara. En un proyecto nuevo hay que repetir el borrado de la red `default` hasta que exista la política `compute.skipDefaultNetworkCreation`, que va en `1-org` | [ADR 0016](adr/0016-borrar-la-red-default.md) |

## Objetivo 3: 99.9 %, RPO ≤ 15 min, RTO ≤ 4 h

| Tipo | Dato | Fecha y evidencia |
|---|---|---|
| **MEDIDO** | **RPO (sin carga):** atraso máximo de la réplica de us-east4 en la hora previa, **4.5 s**; justo antes de promover, 0 s | 22 nov 2026. [simulacro-dr-2026-11-22.md](runbooks/simulacro-dr-2026-11-22.md) |
| **MEDIDO** | **RTO de la base (sin carga):** promover la réplica a principal tardó **36 s** (22:38:57 a 22:39:33) | igual |
| **CÁLCULO** | Disponibilidad de la ruta de prod multiplicando los SLA publicados (pods de GKE, Cloud SQL con HA, Cloud Storage y Cloud KMS): **99.74 %**, unos 112 min de caída al mes. Variante mínima (solo GKE y Cloud SQL): **99.85 %**, unos 65 min | [disponibilidad.md](disponibilidad.md), sección 4 |
| **NO CUMPLIDO** | **99.9 %:** el cálculo queda por debajo en las dos variantes. Basta un eslabón en serie con SLA de 99.9 % para no llegar, y hay dos. La disponibilidad de un mes no se midió y no se puede medir antes del 3 dic: prod no está encendido de forma permanente y no tiene uptime check | [disponibilidad.md](disponibilidad.md), secciones 4, 6 y 7 |
| **NO CUMPLIDO** | Prod no tiene por dónde recibir clientes: no hay dominio, balanceador global, Cloud Armor ni balanceador interno en prod. La demo corre con `replicas: 1`, así que el SLA de pods en varias zonas no aplica | [disponibilidad.md](disponibilidad.md), sección 2 |
| **NO CUMPLIDO** | El RPO con escrituras en curso salió **no válido** (ver la tabla del 26 nov). El único RPO válido sigue siendo el de 4.5 s **sin carga** | [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), sección 5 |
| **NO CUMPLIDO** | No se probó el regreso a us-central1 después de conmutar | [simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md) |
| **NO CUMPLIDO** | Respaldos diarios con Backup and DR: el módulo existe y nunca se aplicó (`PROD_BACKUP_DR` apagado). Hoy la base usa los respaldos nativos de Cloud SQL | [ADR 0023](adr/0023-backup-and-dr-para-cloud-sql.md) |
| **MEDIDO** | **Restauración de un respaldo nativo** de Cloud SQL en dev: el automático del 25 nov 2026 08:00, restaurado en una instancia temporal nueva en **15 min 34 s** (crear la instancia destino tomó 9 min 20 s más). Las bases (`postgres`, `app`) coinciden. **Límites:** prueba a mano con `gcloud`, fuera de Terraform; misma región; las filas **no se compararon** (la base `app` de dev no tiene datos); sin PITR, sin Backup and DR y sin prod | 26 nov 2026, 03:31 a 03:57. [prueba-restauracion-respaldo-2026-11-26.md](runbooks/prueba-restauracion-respaldo-2026-11-26.md) |

**Simulacro de DR con carga, 26 nov 2026 (MEDIDO)** ([levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), [evidencia-2026-11-26/simulacro-resultado.json](runbooks/evidencia-2026-11-26/simulacro-resultado.json))

| Dato | Valor |
|---|---|
| RTO de la aplicación arriba en us-east4 (primera 2xx) | **MEDIDO: 87.7 s** (meta 4 h: cumple) |
| RTO de la base bajo carga (primer INSERT en la promovida) | **MEDIDO: 93.6 s** (promoción de la réplica: 27.7 s) |
| Solicitudes fallidas durante la conmutación (ventana de 15 min) | **MEDIDO: 438 de 4500, 9.73 %** (0 de 4577 antes del corte). Son las solicitudes a us-east4 mientras arrancaba `demo`; no hay punto de entrada común a las dos regiones |
| RPO con escrituras en curso | **NO VÁLIDO.** 0 filas perdidas de 2350, pero el corte simulado (deshabilitar la replicación) dejó a la réplica seguir recibiendo WAL y al promover aplicó 173 filas posteriores al congelamiento. Para un RPO válido hay que cortar la red o detener la primaria (no ensayado) |
| Restauración desde Backup and DR | **PENDIENTE DE MEDIR.** No se encendió (riesgo del PITR con réplica, PR #109). La restauración de un respaldo **nativo** sí se midió después, en dev (fila de arriba) |

## Objetivo 4: CIS sin hallazgos críticos en Security Command Center

| Tipo | Dato | Fecha y evidencia |
|---|---|---|
| **NO CUMPLIDO (no medible)** | **Security Command Center no se corrió.** Para activarlo en un proyecto, el proyecto tiene que pertenecer a una organización, y el sandbox no la tiene. Ningún resultado de esta tabla sale de sus detectores | [cis/controles.md](cis/controles.md), "Qué es y qué no es este documento"; [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| **MEDIDO** (análisis estático) | Revisión del código contra 75 controles del CIS GCP Foundation Benchmark v2.0.0. Con los PR #88 a #92, #101 y #121 fusionados: **44 cumplen en el código, 4 no cumplen y 27 no aplican o no se pueden verificar en el sandbox** | 25 nov 2026. [cis/controles.md](cis/controles.md), sección 5 (conteo "tras fusionar el PR #121"; según `git log`, el #121 se fusionó en `dfc80d3`) |
| **MEDIDO** | checkov sobre todo el repo (`scripts/verificar.sh`): **724 pasan, 0 fallan, 61 omitidas**. fmt y tflint sin hallazgos; Conftest 24/24 | 26 nov 2026, `verificar.sh` completo sobre `main` con el código de la noche ([ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md)) y otra vez al escribir este corte. Antes: 710 / 0 / 61 sobre `95fcd32` y 685 / 0 / 84 sobre `f59d13b` (25 nov) |
| **NO CUMPLIDO** | Los 4 que no cumplen: 1.5 (cuenta de apply con roles de administrador), 2.2 (sink de logs con filtro), 2.3 (Bucket Lock, escrito y apagado en el PR #98) y 4.11 (Confidential Computing) | [ADR 0022](adr/0022-controles-cis-que-no-se-cierran.md) |
| **NO CUMPLIDO** | "Cumple en el código" no quiere decir medido en GCP. El control 2.1 (PR #88) y la parte de 1.6 y 1.8 que vive en `0-bootstrap` (PR #121) solo tienen efecto después de aplicar `0-bootstrap` en local: **se aplicó el 26 nov 2026 a las 06:40 UTC** (6 creados, 2 destruidos; plan posterior "No changes"; Drift manual en verde). Siguen sin comprobarse con un escáner en la nube. Las 8 alertas de 2.4 a 2.11 nunca se probaron provocando cada cambio (sí mandaron correo durante el levantamiento de prod) | [cis/controles.md](cis/controles.md), sección 5; [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), hallazgo 4 |
| **NO CUMPLIDO** | Que checkov pase no quiere decir que se cumpla el CIS. Ejemplo: `CKV_GCP_42` pasa y el control 1.5 no se cumple | igual, sección 1 |
| **NO CUMPLIDO** | La numeración se cotejó contra la documentación de Security Command Center (68 de 75), no contra el PDF de CIS. Los títulos son paráfrasis | igual, sección 1 |

**Nota sobre la fuente.** `cis/controles.md` y el ADR 0022 se escribieron con el PR #121 abierto y por eso dicen "tras fusionar el #121". El #121 ya está en `main`: el conteo 44 / 4 / 27 describe lo que `main` tiene hoy **en el código**. Nada de eso está comprobado en GCP.

## Especificación contra entrega

Una fila por cada punto del PDF del reto ("Especificación del Proyecto: Datacenter en GCP con Terraform"). Estados:

| Estado | Significado |
|---|---|
| **Cumplido** | Lo pide el PDF y está en el repositorio; si lleva evidencia de la nube, está MEDIDA y enlazada |
| **Parcial** | Una parte está; se dice cuál falta |
| **No cumplido** | No está, o está de otra forma que el PDF; se dice el motivo |
| **Fuera (sin organización)** | Exige una organización de GCP, que el sandbox no tiene. Puede existir como código sin desplegar ([ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md)) |

Los nombres de módulo del PDF no siempre coinciden con los del repositorio: cuando no, se dice en la fila. Los módulos de `modules/` son 24.

### Objetivos medibles

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| 1. Desde cero en menos de 90 min con un solo pipeline | **Parcial** | 22 min 32 s medidos, sin partir de cero en todo, con 1 aprobación y sin la aplicación | sección «Objetivo 1» de este documento |
| 2. Cero recursos manuales en producción (Cloud Asset Inventory) | **Parcial** | 0 creados a mano en lo que compara el script, solo en el sandbox | sección «Objetivo 2» de este documento |
| 3. 99.9 %, RPO ≤ 15 min, RTO ≤ 4 h | **No cumplido** | 99.74 % por cálculo con SLA. El RTO sí cumple (medido con carga); el RPO con carga no es válido | sección «Objetivo 3» de este documento |
| 4. CIS sin hallazgos críticos en Security Command Center | **No cumplido** | Motivo: Security Command Center exige organización y no se corrió. Solo análisis estático (44 / 4 / 27) | sección «Objetivo 4» de este documento |

### Dentro del alcance

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| Jerarquía de organización, carpetas, proyectos, facturación y políticas de organización | **Fuera (sin organización)** | `stages/1-org` y `stages/4-projects` existen como código con pruebas simuladas, nunca aplicados. El presupuesto con alertas está escrito y apagado: falta un permiso sobre la cuenta de facturación | [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md), [ADR 0027](adr/0027-presupuesto-con-alertas-apagado.md), [aplicar-org-y-proyectos.md](runbooks/aplicar-org-y-proyectos.md) |
| Red: Shared VPC hub-and-spoke, subredes, Cloud NAT, Cloud DNS, firewall, balanceadores y Cloud Armor | **Parcial** | Hub-and-spoke con peering (no Shared VPC), subredes, NAT, DNS y firewall desplegados. Balanceador global y Cloud Armor sin desplegar (sin dominio); balanceador interno solo en dev, probado y apagado | Filas de "Componentes" abajo |
| Conectividad híbrida: HA VPN (Interconnect opcional) | **Parcial** | **MEDIDO el 26 nov contra la oficina simulada** (encendida y apagada por el pipeline, PR #160 y #164): túneles y BGP arriba y dev alcanza la oficina por IP privada; el reenvío DNS no resuelve (ver "Componentes"). Nunca probada contra las oficinas reales. Interconnect: no hay código (opcional; el circuito está fuera de alcance) | [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md), [red/AVANCE.md](red/AVANCE.md) |
| Cómputo: Compute Engine (MIG), GKE y Cloud Run | **Parcial** | GKE desplegado; Cloud Run probado en dev el 23 nov, **re-probado el 26 nov** y apagado; MIG no se construye | [ADR 0020](adr/0020-mig-no-se-construye.md), [ADR 0018](adr/0018-alcance-de-la-fase-3.md) |
| Almacenamiento y datos: Cloud Storage, Filestore, Cloud SQL y Memorystore | **Parcial** | Storage y Cloud SQL desplegados; Memorystore probado en dev el 23 nov, **re-probado el 26 nov** (también contra el plan del CI) y apagado; Filestore sin desplegar | [ADR 0009](adr/0009-computo-y-datos.md), [ADR 0017](adr/0017-contrasena-de-redis-en-el-estado.md), [ADR 0019](adr/0019-filestore-sin-desplegar.md) |
| Seguridad e identidad: IAM, Cloud KMS, Secret Manager, VPC Service Controls y Security Command Center | **Parcial** | IAM, KMS y Secret Manager aplicados. VPC Service Controls y Security Command Center exigen organización | [ADR 0008](adr/0008-llaves-y-secretos.md), [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| Observabilidad: Cloud Logging, Monitoring, alertas y exportación de logs de auditoría | **Cumplido** | Bucket de logs con CMEK y sink, alertas, tablero y canal de correo; el canal mandó correo durante el levantamiento de prod. La retención bloqueada va aparte (no cumplida) | [ADR 0010](adr/0010-observabilidad.md), [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), hallazgo 4 |
| Respaldo y recuperación: Backup and DR Service y réplicas en región secundaria | **Parcial** | Réplica de Cloud SQL en us-east4 medida en dos simulacros. Backup and DR nunca se aplicó | [ADR 0023](adr/0023-backup-and-dr-para-cloud-sql.md), [simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md) |
| Repositorio Terraform, pipeline CI/CD y documentación operativa | **Cumplido** | Existen los tres; el detalle de cada parte está en las tablas siguientes | [README.md](../README.md) |

### Componentes del datacenter (configuración mínima exigida)

| Componente: punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| Organización y gobierno: carpetas por entorno; políticas sin IP pública en VM, sin llaves de cuentas de servicio y regiones permitidas | **Fuera (sin organización)** | Código en `1-org` (5 carpetas, 7 políticas de organización), sin desplegar. Módulos `folder`, `org-policies` y `project` (el PDF dice `org`, `folders` y `project-factory`). En el sandbox las reglas se cumplen por código y validaciones, no por política heredada | [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md), [ADR 0026](adr/0026-regiones.md) |
| Identidad y acceso: grupos por rol; sin permisos a usuarios individuales; mínimo privilegio | **Parcial** | Workload Identity Federation sin llaves (0 llaves `USER_MANAGED`). Los grupos solo existen en el código de `1-org` (sin organización no hay grupos). Hay un `owner` personal (con alerta) y la cuenta de apply tiene 18 roles de administrador (CIS 1.5, riesgo aceptado) | [ADR 0006](adr/0006-bootstrap-permanente-y-wif.md), [ADR 0022](adr/0022-controles-cis-que-no-se-cierran.md), [ADR 0025](adr/0025-owner-personal-con-alerta.md) |
| Red núcleo: hub-and-spoke con **Shared VPC** | **No cumplido** | Desviación decidida: una VPC por entorno unida al hub con VPC peering, no una Shared VPC con subredes por entorno. Motivo: el aislamiento no depende de una sola regla de firewall. Límite conocido: la oficina no alcanza Cloud SQL ni Memorystore (peering no transitivo) | [ADR 0001](adr/0001-peering-vs-ncc.md) |
| Red núcleo: Cloud Router | **Cumplido** | Un Cloud Router por spoke para Cloud NAT (`modules/network-spoke`, p. ej. `bnt-dev-net-spoke-us-central1-nat-cr`) y uno en el hub para la HA VPN con BGP (`bnt-common-net-hub-vpn-cr`, `modules/network-hub`). El del hub tuvo sus 2 sesiones BGP `UP` el 26 nov contra la oficina simulada | `modules/network-spoke/main.tf`, `modules/network-hub/main.tf`, [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md) |
| Red núcleo: subredes privadas y Private Google Access | **Cumplido** | En todas las subredes; redes de dev, qa y prod creadas por el pipeline con plan posterior "No changes" | [red/AVANCE.md](red/AVANCE.md), [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md) |
| Red núcleo: flow logs al 50 % | **No cumplido** | Desviación decidida: el repo usa muestreo del **100 %** (1.0) porque lo pide el control CIS 3.8 (PR #91). La variable admite bajar a 0.5 | [cis/controles.md](cis/controles.md), fila 3.8 |
| Seguridad perimetral: denegar todo por defecto | **Cumplido** | Política de firewall de red con deny-all y reglas mínimas (IAP, sondas, interno, negación de los otros entornos), en las 4 raíces de red | [red/AVANCE.md](red/AVANCE.md) |
| Seguridad perimetral: reglas por etiqueta segura | **No cumplido** | Las reglas filtran por rango de IP y, las del LLM, por cuenta de servicio. No hay etiquetas seguras (secure tags) en `modules/firewall` | `modules/firewall/main.tf` |
| Seguridad perimetral: firewall jerárquico | **Fuera (sin organización)** | `modules/firewall` trae la variante jerárquica (`use_hierarchical_policy`), apagada: la política jerárquica se pone sobre carpetas | `modules/firewall/main.tf` |
| Seguridad perimetral: Cloud Armor con políticas OWASP | **No cumplido** | El módulo `cloud-armor` existe (OWASP `sqli` y `xss`, Log4Shell, límite por IP) y ninguna raíz lo llama. Motivo: sin dominio no hay balanceador global donde colgarlo | [ADR 0018](adr/0018-alcance-de-la-fase-3.md), [red/AVANCE.md](red/AVANCE.md) |
| Seguridad perimetral: Cloud IDS | **No cumplido** | No hay código ni ADR de Cloud IDS (`google_cloud_ids_endpoint` no aparece en el repositorio) | — |
| Balanceo: HTTPS global con certificados administrados | **No cumplido** | Motivo: no hay dominio, así que no hay certificado ni balanceador global. Prod no tiene punto de entrada para clientes | [disponibilidad.md](disponibilidad.md), sección 2 |
| Balanceo: ILB para servicios internos | **Parcial** | Módulo `internal-lb` (el PDF dice `load-balancer`) hacia Cloud Run, aplicado y probado en dev el 23 nov y apagado. **Re-probado el 26 nov** (PR #157 encender, #158 apagar): 200 con token, 403 sin token; la primera llamada sin token, ~2 min después de crearlo, dio 503 (propagación, no investigado). Solo HTTP, sin certificado. No está en prod | [ADR 0018](adr/0018-alcance-de-la-fase-3.md), [ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md), [prueba-fase3.txt](runbooks/evidencia-2026-11-26/prueba-fase3.txt) |
| DNS: zonas privadas por entorno | **Cumplido** | Zona `<env>.gcp.bnt.internal.` por spoke y zona de `googleapis.com`, desplegadas con las redes | [red/AVANCE.md](red/AVANCE.md) |
| DNS: reenvío condicional hacia on-premises | **Parcial** | Zona de reenvío y política entrante en el hub. **MEDIDO el 26 nov contra la oficina simulada** (DNS 192.168.0.53, PR #159 y #160): las consultas **salen** y llegan al DNS de la oficina desde `35.199.192.0/19`, pero la **respuesta no vuelve**: la VPC simulada la manda por su ruta especial hacia ese rango y no por la VPN (visto en flow logs). Dos intentos (el segundo con el bit RA, PR #163); la sonda de dev nunca resolvió. Contra una oficina real (fuera de GCP) no está probado; el reenvío entrante (oficina → GCP) tampoco | [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md), sección 4; [red/AVANCE.md](red/AVANCE.md) |
| Conectividad híbrida: HA VPN con 2 túneles y BGP | **Parcial** | `hybrid-connectivity` con 2 túneles y BGP, y una oficina simulada (`enable_onprem_simulation`). **MEDIDO el 26 nov en la simulación**, encendida por el pipeline (PR #160, Apply 45782446900, 3 min 55 s) y apagada (PR #164, Apply 45789614675): 4 túneles `ESTABLISHED`, 2 sesiones BGP `UP`, el hub aprende `192.168.0.0/24` y la oficina los rangos de GCP. El SLA de 99.99 % no se verificó (es el publicado; nada se midió durante un mes). Interconnect: no hay código (opcional). Falta la ventana con Banorte para la oficina real | [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md), [red/AVANCE.md](red/AVANCE.md), [ADR 0005](adr/0005-secreto-vpn-en-estado.md) |
| Cómputo virtual: imágenes endurecidas, Shielded VM, autoescalado y autocuración (MIG, `compute-mig`) | **No cumplido** | Decisión del equipo: no se construye el MIG. La única VM (LLM) tiene Shielded VM pero no es un grupo | [ADR 0020](adr/0020-mig-no-se-construye.md) |
| Contenedores: GKE privado, regional en prod, Workload Identity y Binary Authorization | **Cumplido** | Autopilot privado (regional), Workload Identity y Binary Authorization medidos: imagen sin firma rechazada en dev y en prod | [prueba-binary-authorization-2026-11-22.md](runbooks/prueba-binary-authorization-2026-11-22.md), [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md) |
| Contenedores: Cloud Run | **Parcial** | Aplicado y probado en dev el 23 nov (200 con token, 403 sin token) y apagado. **Re-probado el 26 nov** (PR #157 y #158, `scripts/prueba-fase3.sh`): 200 con token, 403 sin token. No está en prod | [ADR 0018](adr/0018-alcance-de-la-fase-3.md), [ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md), [prueba-fase3.txt](runbooks/evidencia-2026-11-26/prueba-fase3.txt) |
| Almacenamiento: Cloud Storage con CMEK, versionado y reglas de ciclo de vida | **Cumplido** | `modules/storage` con CMEK, versionado y ciclo de vida; el bucket de dev está aplicado | [ADR 0009](adr/0009-computo-y-datos.md) |
| Almacenamiento: Persistent Disk con CMEK | **Parcial** | Los discos de las VMs llevan CMEK: la del LLM (`modules/llm-server`, `kms_key_self_link`) y las de la oficina simulada y la sonda (26 nov, con la llave `gke` de dev como excepción de prueba). Los **discos de arranque de los nodos de GKE no**: `modules/gke` solo cifra los secretos de etcd (`database_encryption`) y no fija `boot_disk_kms_key`. Choca con la regla 4 de `CLAUDE.md`. No se arregló: cambiarlo podría recrear el clúster de dev | `modules/gke/main.tf`, `modules/llm-server/main.tf`, [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md), sección 1 |
| Almacenamiento: Filestore | **No cumplido** | Módulo con pruebas simuladas, nunca aplicado. Motivo: costo (~250 USD/mes, ESTIMADO) y faltan llave, API y roles | [ADR 0019](adr/0019-filestore-sin-desplegar.md) |
| Bases de datos: Cloud SQL con HA regional en prod, IP privada y réplica en región DR | **Cumplido** | Medido en prod el 24 y el 25-26 nov: HA, solo IP privada, CMEK, réplica en us-east4 promovida en el simulacro | [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md), [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md) |
| Bases de datos: Memorystore | **Parcial** | Aplicado y probado en dev el 23 nov y **re-probado el 26 nov** (PR #157 y #158): `PONG`/`SET`/`GET` con TLS y la contraseña **leída de Secret Manager por el pod** con Workload Identity (primera vez que se prueba la ruta del PR #120); sin contraseña `NOAUTH`, con una falsa `WRONGPASS`, sin TLS conexión cortada. **Permiso de la cuenta de plan arreglado y probado:** el plan del CI del #158 y el Drift 45777491487 pasaron con Redis encendido (antes `Error 403 … getAuthString`). Apagado después. No está en prod; la contraseña queda en el estado | [ADR 0017](adr/0017-contrasena-de-redis-en-el-estado.md), [ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md), [prueba-fase3.txt](runbooks/evidencia-2026-11-26/prueba-fase3.txt) |
| Llaves: rotación cada 90 días | **Parcial** | Las llaves simétricas de `modules/kms` rotan cada 90 días (una validación no admite más de 90). La llave asimétrica de firma de imágenes no rota sola (Cloud KMS no lo hace); su rotación manual no se ha ensayado | [ADR 0008](adr/0008-llaves-y-secretos.md), [rotar-llave-firma.md](runbooks/rotar-llave-firma.md) |
| Secretos sin texto plano en Terraform | **Parcial** | No hay secretos en el código ni en `tfvars`. Pero tres valores quedan en el **estado**: la clave de la VPN, la contraseña de Redis y el token del LLM | [ADR 0005](adr/0005-secreto-vpn-en-estado.md), [ADR 0017](adr/0017-contrasena-de-redis-en-el-estado.md), [ADR 0015](adr/0015-servidor-llm.md) |
| Perímetro de datos: VPC Service Controls para prod | **Fuera (sin organización)** | Módulo `vpc-sc` y perímetro de prod en `4-projects`, en dry-run, sin desplegar | [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| Monitoreo: sinks de auditoría a bucket con **retención bloqueada** | **No cumplido** | El sink y el bucket con CMEK sí están. La retención con Bucket Lock está escrita y **apagada** (`log_retention_locked = false`, PR #98). Motivo: es irreversible y lo decide el dueño del proyecto (CIS 2.3) | [ADR 0022](adr/0022-controles-cis-que-no-se-cierran.md) |
| Monitoreo: alertas y dashboards base | **Cumplido** | 4 alertas de operación, 8 de auditoría (CIS 2.4 a 2.11), alerta de uso del `owner` y tablero. Lectura del 26 nov: tablero `bnt-datacenter` y **13 políticas de alerta habilitadas**. Las 8 de auditoría no se probaron una por una | [ADR 0010](adr/0010-observabilidad.md), [cis/controles.md](cis/controles.md) |
| Monitoreo: Security Command Center | **No cumplido** | Motivo: exige organización; no se pudo activar | [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| Respaldo y DR: Backup and DR con políticas diarias y retención de 30 días | **No cumplido** | Módulo `backup-dr` (plan diario, 30 días) nunca aplicado: riesgo del PITR con réplica y bóveda sin CMEK. Lo que sí hay son los respaldos nativos de Cloud SQL, con una restauración medida en dev (15 min 34 s) | [ADR 0023](adr/0023-backup-and-dr-para-cloud-sql.md), [prueba-restauracion-respaldo-2026-11-26.md](runbooks/prueba-restauracion-respaldo-2026-11-26.md) |
| Respaldo y DR: región secundaria us-east4 | **Cumplido** | Réplica de Cloud SQL y clúster de DR en us-east4; simulacro con carga del 26 nov dentro del RTO | [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), [ADR 0026](adr/0026-regiones.md) |

### Estructura del repositorio y estado remoto

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| `modules/` con los módulos de la lista (`project-factory`, `network-hub`, `network-spoke`, `firewall`, `hybrid-connectivity`, `gke`, `compute-mig`, `cloud-sql`, `storage`, `kms`, `observability`, `backup-dr`) | **Parcial** | 24 módulos. Faltan `compute-mig` (ADR 0020) y un módulo `observability` (la observabilidad es la raíz `stages/6-observability`). `project-factory` se llama `project`. De la columna "Módulo Terraform" de Componentes tampoco hay módulo `secrets` (Secret Manager vive en `stages/2-security/secrets.tf`) ni `log-export` (el sink está en `6-observability`); `org`/`folders` son `org-policies`/`folder` y `load-balancer` es `internal-lb` | `modules/` |
| Contenido por etapa: `1-org` con logging central y SCC; `2-security` con KMS, Secret Manager y VPC-SC | **Parcial** | KMS y Secret Manager están en `2-security`. El logging central está en `6-observability`, no en `1-org`; VPC-SC está en `4-projects` (módulo `vpc-sc`), no en `2-security`; SCC no tiene código (exige organización) | `stages/6-observability`, `stages/4-projects`, [ADR 0010](adr/0010-observabilidad.md), [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| `stages/0-bootstrap` a `5-workloads` y `3-networks/envs/{dev,qa,prod}` | **Cumplido** | Las 6 etapas existen, más `6-observability`. `3-networks` tiene además `envs/shared` (el hub) | `stages/` |
| `4-projects/envs/{dev,qa,prod}` | **No cumplido** | `4-projects` es una sola raíz que crea los proyectos con `for_each` sobre un mapa, sin carpetas `envs/`. Además no está desplegada (sin organización) | `stages/4-projects/main.tf`, [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| `5-workloads/envs/{dev,qa,prod}` | **Cumplido** | Las tres existen. dev y prod se aplicaron; qa es código, nunca aplicado | `stages/5-workloads/envs/` |
| `policies/` con reglas OPA/Conftest | **Cumplido** | 3 reglas (bucket público, Shielded VM, etiquetas) y 24 casos de prueba | [politicas-como-codigo.md](runbooks/politicas-como-codigo.md) |
| `tests/` con `terraform test` y Terratest | **Parcial** | Las pruebas viven en `tests/` dentro de cada módulo y raíz (43 archivos, 523 bloques `run`, contados el 26 nov ~10:05 con `git grep -c '^run "'`). No hay Terratest | `modules/*/tests/`, `stages/**/tests/` |
| Orden 0 → 5 con `terraform_remote_state`; la etapa 0 una vez con credenciales de administrador y el resto solo desde el pipeline | **Parcial** | El orden y las lecturas de estado sí. Pero ha habido aplicaciones en local fuera de la etapa 0: prod el 23 nov, quitar `deletion_protection` para destruir prod y el clúster de dev el 25 nov | [medicion-completa-2026-11-23.md](runbooks/medicion-completa-2026-11-23.md), [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md) |
| Backend `gcs` en el proyecto semilla, un prefijo por etapa y entorno | **Cumplido** | Un prefijo por raíz (p. ej. `3-networks/prod`, `5-workloads/prod`) | [migrar-estado.md](runbooks/migrar-estado.md) |
| Bucket con versionado, CMEK, acceso uniforme y bloqueo de estado | **Cumplido** | `stages/0-bootstrap/state.tf`: versionado, CMEK con rotación de 90 días, acceso uniforme y prevención de acceso público; bloqueo nativo de `gcs` | [ADR 0006](adr/0006-bootstrap-permanente-y-wif.md) |
| Solo la cuenta de servicio de cada etapa lee y escribe su prefijo | **No cumplido** | Hay dos cuentas para todas las etapas (plan, de solo lectura, y apply), con acceso a todo el bucket | [ADR 0006](adr/0006-bootstrap-permanente-y-wif.md) |

### Convenciones obligatorias

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| `required_version = ">= 1.9"`, `google` y `google-beta` en `~> 6.0`, `.terraform.lock.hcl` versionado | **Cumplido** | 35 `versions.tf` con `>= 1.9` y uno con `>= 1.11` (`memorystore`, por un argumento de solo escritura); 37 restricciones `~> 6.0`; 12 archivos de lock versionados, uno por raíz | `versions.tf` de cada carpeta |
| Nombres `<empresa>-<entorno>-<dominio>-<recurso>` | **Cumplido** | Prefijo `bnt`: `bnt-dev-app-sql`, `bnt-common-net-hub`, `bnt-dev-app-llm` | Nombres de recursos citados en los runbooks |
| Etiquetas `env`, `app`, `owner`, `cost_center`, `managed_by` en todo recurso | **Cumplido** | La regla `etiquetas` de Conftest las exige sobre el plan; 0 fallas en las 5 raíces del pipeline y en qa, prod y dev con todo encendido (26 nov). Solo se revisan las raíces de `TF_ROOTS` | [politicas-como-codigo.md](runbooks/politicas-como-codigo.md) |
| Cada módulo con `README.md` de terraform-docs, `variables.tf` con descripción y validaciones, `outputs.tf` y un ejemplo en `examples/` | **Cumplido** | **MEDIDO el 26 nov**, al escribir este documento, con un bucle propio sobre `modules/*/` que exige `README.md`, `examples/*/*.tf` y `tests/*.tftest.hcl` (el comando de la comprobación anterior del 26 nov no está registrado en el repo): **`modulos=24 incompletos=0`**. Los 24 README tienen las marcas de terraform-docs, los 24 tienen `outputs.tf` y validaciones. No se comprobó que cada README esté al día con su código | `modules/*/` |
| Sin secretos en código ni en `tfvars`; se leen de Secret Manager | **Parcial** | Igual que "Secretos sin texto plano": nada en código ni en `tfvars`, pero tres valores quedan en el estado | [ADR 0005](adr/0005-secreto-vpn-en-estado.md), [ADR 0017](adr/0017-contrasena-de-redis-en-el-estado.md), [ADR 0015](adr/0015-servidor-llm.md) |
| Pipeline autenticado por Workload Identity Federation, sin llaves JSON | **Cumplido** | Cuentas de plan, apply, build y deploy sin llaves; 0 llaves `USER_MANAGED` en el proyecto (25 nov) | [ADR 0006](adr/0006-bootstrap-permanente-y-wif.md), sección «Objetivo 2» de este documento |

### Flujo del pipeline

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| 1. Pull request: `fmt -check`, `validate`, `tflint` y checkov | **Cumplido** | Job `verificar` de `ci.yml` (`scripts/verificar.sh`). En el PR #143 checkov rechazó el bucket público (corrida 45749979998); repetido el 26 nov con el PR #156 (CI 45775685365, `verificar` rojo a los 3 min 51 s) | [politicas-como-codigo.md](runbooks/politicas-como-codigo.md) |
| 2. Políticas como código sobre el plan en JSON (OPA/Conftest) | **Cumplido** | **MEDIDO:** el PR de demostración #143 (bucket público en `5-workloads/dev`) fue rechazado por la regla `bucket_publico` en la corrida 45749979943 del workflow Políticas, 26 nov 03:36. El PR se cerró sin fusionar. **Repetido el 26 nov** con el PR #156 (cerrado sin fusionar): Conftest rojo **24 s** después de abrirlo, 2 FAIL de `bucket_publico` (corrida 45775685513) | [politicas-como-codigo.md](runbooks/politicas-como-codigo.md) |
| 3. Plan por etapa comentado en el PR, con estimación de costo (Infracost) | **Parcial** | El plan por raíz se comenta en el PR. `infracost.yml` **sí está en `main`** (PR #111), pero falta el secreto `INFRACOST_API_KEY` y todas las corridas se saltan con un aviso (p. ej. 45762512535, 26 nov): nunca ha comentado un costo | [ADR 0007](adr/0007-pipeline-sin-github-pro.md), deuda 7 |
| 4. Merge a `main` aplica automáticamente en dev | **Cumplido** | `apply.yml` en cada push a `main`; medido en varias corridas | [medicion-pipeline-2026-11-23.md](runbooks/medicion-pipeline-2026-11-23.md) |
| 5. Promoción: qa tras pruebas en dev; prod solo con aprobación de dos revisores (entorno protegido) | **Parcial** | qa corre después del apply de dev, sin pruebas entre medio. Prod pide 2 aprobaciones por etapa con `trstringer/manual-approval`, pero solo se ha ejercido reducida a 1 persona que además lanzó la corrida. No hay entorno protegido (plan gratuito) | [ADR 0007](adr/0007-pipeline-sin-github-pro.md), `.github/workflows/apply.yml` |
| 6. Drift diario | **Cumplido** | `drift.yml` diario; abre un issue si hay cambios (ejemplo real: issue #7, 22 nov). Corridas programadas del 24 y 25 nov en `success`; el 26 nov, Drift 45777491487 en 28 s: 5 raíces "Sin drift" con Redis, Cloud Run y el ILB encendidos | [respuesta-a-drift.md](runbooks/respuesta-a-drift.md) |

### Gobierno

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| Ramas protegidas | **No cumplido** | Motivo: repo privado en plan gratuito, sin protección de rama. Solo hay una alerta de push directo, que detecta y no bloquea | [ADR 0007](adr/0007-pipeline-sin-github-pro.md), deudas 1 a 3 |
| CODEOWNERS por etapa (red, seguridad, plataforma) | **Parcial** | `.github/CODEOWNERS` con las tres áreas (PR #134). En plan gratuito no tiene efecto y sin protección de rama no obliga | [ADR 0007](adr/0007-pipeline-sin-github-pro.md), deuda 8 |
| Una cuenta de servicio por etapa con permisos mínimos | **No cumplido** | Hay una cuenta de plan y una de apply para todas las etapas (más build y deploy). Motivo: más cuentas y reglas de WIF; no evaluado a fondo | [ADR 0006](adr/0006-bootstrap-permanente-y-wif.md), [ADR 0022](adr/0022-controles-cis-que-no-se-cierran.md), "Alternativas" |
| Versionado semántico de módulos con etiquetas Git (`modules/gke/v1.2.0`) | **No cumplido** | Hay una propuesta escrita, pero **no se ha creado ninguna etiqueta** y las raíces usan rutas relativas | [versionado-modulos.md](versionado-modulos.md) |
| ADR en `docs/adr/` | **Cumplido** | 27 ADR | [adr/README.md](adr/README.md) |

### Criterios de aceptación

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| Despliegue desde cero (etapas 0 a 5) en una organización de prueba sin errores ni pasos manuales fuera de la etapa 0 | **No cumplido** | Motivo: no hay organización de prueba. Lo más cercano es la corrida del 24 nov en el sandbox, que no partió de cero y no incluye `1-org` ni `4-projects` | sección «Objetivo 1» de este documento, [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| Un segundo `terraform plan` inmediatamente después del apply reporta cero cambios en todas las etapas | **Parcial** | **MEDIDO**, "No changes" en todas las raíces desplegadas: las 9 (0-bootstrap, 2-security, red shared/dev/qa/prod, 5-workloads dev/prod y 6-observability) el 23 y el 24 nov; las 6 del pipeline el 23 nov; las 5 del pipeline el 26 nov. Falta en `1-org`, `4-projects` y `5-workloads/qa`, que nunca se aplicaron | [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md) y [plan-9-raices.txt](runbooks/evidencia-2026-11-24/plan-9-raices.txt), [medicion-completa-2026-11-23.md](runbooks/medicion-completa-2026-11-23.md), [medicion-pipeline-2026-11-23.md](runbooks/medicion-pipeline-2026-11-23.md), [politicas-como-codigo.md](runbooks/politicas-como-codigo.md) |
| `terraform destroy` en dev elimina todo sin dejar huérfanos | **No cumplido** | **No medido en dev.** El análisis y el procedimiento están escritos (PR #161, **no ejecutado**): qué quedaría huérfano y por qué; no hay workflow de destroy. Lo decide el dueño. Evidencia parcial: la red de qa (20 recursos) se destruyó completa el 23 y el 24 nov, al segundo intento (el primero falla por una operación de peering en curso). La red de prod deja 3 restos de Private Service Access que Google libera horas después de borrar Cloud SQL. Deuda: hacer que la conexión de PSA espere, y medir dev | [analisis-destroy-dev.md](runbooks/analisis-destroy-dev.md), [medicion-completa-2026-11-23.md](runbooks/medicion-completa-2026-11-23.md), [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md), [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), sección 7 |
| El pipeline bloquea un PR que viola una política (bucket público) | **Parcial** | **MEDIDO:** el PR #143 quedó en rojo por Conftest (corrida 45749979943) y por checkov (45749979998). **Repetido el 26 nov** con el PR #156: Conftest rojo a los 24 s (45775685513) y checkov rojo (45775685365); se cerró sin fusionar. Sin protección de rama, un PR en rojo **no impide** pulsar "fusionar". En el plan gratuito con repo privado no hay forma de impedir el merge de un PR en rojo; solo con GitHub Pro/Team o haciendo público el repositorio (decisión del dueño). | [politicas-como-codigo.md](runbooks/politicas-como-codigo.md), "Límites" |
| Una VM en prod alcanza un host on-premises por IP privada y resuelve su DNS | **Parcial** | **MEDIDO el 26 nov con una VM de dev contra la oficina simulada** (PR #159, #160, #163 y #164). **IP privada: sí.** La sonda de dev (10.10.15.215) hace ping al host 192.168.0.10 a través del hub y la HA VPN (flow logs: `hub-tunnel-1` → `sim-tunnel-1`). **DNS por reenvío: no.** La consulta llega al DNS de la oficina y la respuesta no vuelve (ruta especial de retorno de la VPC simulada; causa en el runbook). **No probado:** una VM en prod, la oficina real, HTTP por IP | [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md), [evidencia-2026-11-26/oficina-simulada.txt](runbooks/evidencia-2026-11-26/oficina-simulada.txt) |
| Security Command Center sin hallazgos críticos ni altos | **No cumplido** | Motivo: exige organización; no se corrió | sección «Objetivo 4» de este documento |
| El simulacro de DR restaura Cloud SQL y una carga de GKE en us-east4 dentro del RTO | **Cumplido** | **MEDIDO el 26 nov:** aplicación en us-east4 en 87.7 s y base promovida aceptando escrituras en 93.6 s (meta 4 h). Límites: aprobación reducida, RPO con carga no válido, sin restaurar desde respaldo en us-east4 | [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), sección 5 |
| Cada módulo tiene README, ejemplo funcional y al menos una prueba automatizada | **Cumplido** | **MEDIDO el 26 nov:** `modulos=24 incompletos=0`. "Funcional" quiere decir que el ejemplo pasa `terraform validate` en `scripts/verificar.sh`; ningún ejemplo se aplicó contra GCP | `modules/*/`, `scripts/verificar.sh` |

### Estrategia de pruebas

| Nivel del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| Estático (fmt, validate, tflint, checkov), en cada PR | **Cumplido** | Job `verificar` del CI. En local el 26 nov sobre `e163cb7`: fmt y tflint sin hallazgos, checkov 724 / 0 / 61 | `scripts/verificar.sh` |
| Políticas (OPA/Conftest) sobre el plan, en cada PR | **Cumplido** | Workflow Políticas; 24 casos en `policies/politicas_test.rego` | [politicas-como-codigo.md](runbooks/politicas-como-codigo.md) |
| Unitario (`terraform test` con `mock_provider`), en cada PR | **Cumplido** | 523 bloques `run` en 43 archivos (contados el 26 nov ~10:05 con `git grep -c '^run "'`); `verificar.sh test` en 46 s. Aparte, 31 pruebas de Python del script de inventario y 24 casos de Conftest | `modules/*/tests/`, `stages/**/tests/` |
| Integración (Terratest en proyecto efímero), nocturno y antes de cada versión | **No cumplido** | No hay Terratest ni proyecto efímero. Las pruebas en la nube fueron a mano, en el sandbox, y están en los runbooks | `docs/runbooks/` |
| Extremo a extremo (despliegue completo en organización de prueba), al cierre de cada sprint | **No cumplido** | Motivo: no hay organización de prueba. Las mediciones de punta a punta (22, 23, 24 y 25-26 nov) son en el sandbox y no al cierre de cada sprint | sección «Objetivo 1» de este documento |

### Documentación entregable

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| `README.md` raíz con requisitos, orden de despliegue y comandos | **Cumplido** | Secciones "Requisitos", "Orden de las raíces" y "Cómo desplegar desde cero" | [README.md](../README.md) |
| Diagramas de arquitectura y red actualizados | **Cumplido** | Mermaid de arquitectura, red, prod en dos regiones y pipeline (PR #138) | [diagramas.md](diagramas.md), [red/diagrama-red.md](red/diagrama-red.md) |
| Runbook: alta de un nuevo proyecto de aplicación | **Cumplido** | Escrito; nunca ensayado (y la parte con organización, nunca ejecutada) | [alta-proyecto-aplicacion.md](runbooks/alta-proyecto-aplicacion.md) |
| Runbook: rotación de llaves | **Cumplido** | Escrito para la llave de firma (las simétricas rotan solas); no ensayado de punta a punta | [rotar-llave-firma.md](runbooks/rotar-llave-firma.md) |
| Runbook: conmutación a DR | **Cumplido** | Escrito y ensayado (22 nov sin carga, 26 nov con carga) | [conmutacion-dr.md](runbooks/conmutacion-dr.md), [simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md) |
| Runbook: respuesta a drift | **Cumplido** | Escrito; la ruta "revertir con Apply" no se ha ensayado | [respuesta-a-drift.md](runbooks/respuesta-a-drift.md) |
| ADR de cada decisión relevante (regiones, GKE vs. VM, herramienta de CI/CD) | **Cumplido** | Regiones: ADR 0026. GKE vs. VM: ADR 0009 y 0020. CI/CD: ADR 0007 | [adr/README.md](adr/README.md) |
| 3 sesiones de transferencia de conocimiento de 2 horas | **No cumplido** | Hay un temario propuesto de las 3 sesiones con sus laboratorios (PR #162), **no impartidas**: sin fecha ni asistentes registrados | [transferencia-conocimiento.md](transferencia-conocimiento.md) |

### Supuestos, riesgos y costos

Puntos de las secciones "Resumen", "Supuestos", "Arquitectura", "Variables por entorno", "Plan de trabajo", "Riesgos" y "Estimación de costo" del PDF que no tenían fila. Salen de la auditoría del 26 nov contra el PDF; cada estado se volvió a comprobar en el repositorio sobre `e163cb7`.

| Punto del PDF | Estado | Qué hay y por qué | Evidencia |
|---|---|---|---|
| Supuesto: el cliente tiene una organización de GCP con Cloud Identity o Google Workspace y una cuenta de facturación activa | **Fuera (sin organización)** | El supuesto no se cumplió: un solo proyecto sandbox, sin organización ni cuenta de facturación propia. De aquí salen las demás filas "Fuera". Cloud Identity no se usa | [ADR 0004](adr/0004-modo-sandbox.md), [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| Región primaria us-central1 y secundaria us-east4, "ambas deben confirmarse con el cliente" | **Parcial** | Decididas por el equipo y validadas en las variables de los módulos. **No se confirmaron con Banorte** (no se preguntó) | [ADR 0026](adr/0026-regiones.md) |
| Residencia de datos: si la hay, evaluar northamerica-south1 (Querétaro) | **Parcial** | Queda como pregunta sin responder (pendiente 6 de `CLAUDE.md`); no se preguntó a Banorte ni se evaluó la región. `gcp.resourceLocations` está en `1-org`, sin aplicar | [ADR 0026](adr/0026-regiones.md) |
| Rangos IP sin solaparse con on-premises; plan de direccionamiento del cliente antes de la fase 2; riesgo "validación de CIDR en variables" | **Parcial** | **Validación: sí.** `modules/network-hub/cidr.tf` y `modules/network-spoke/cidr.tf` calculan los solapamientos y una precondición los rechaza, con casos `expect_failures` en `modules/network-spoke/tests/`. **Plan del cliente: no.** Los rangos son decisión del equipo; Banorte no entregó ni firmó un plan | `modules/network-*/cidr.tf`, [red/plan-ip.md](red/plan-ip.md) |
| On-premises y usuarios de Internet solo entran por el hub; los entornos sin IP pública ni conectividad directa entre sí | **Parcial** | **Lectura del 26 nov (MEDIDO, solo lectura):** 0 VMs con IP pública, la única IP externa es la de Cloud NAT, peering hub↔dev `ACTIVE` y ningún peering entre entornos; la política de dev niega 10.20/16 y 10.30/16 (prioridad 500) y termina en deny-all. La oficina simulada entró por el hub (ver criterio de la VM). **No hay prueba de tráfico** registrada de que dev no alcance qa o prod (hoy solo existe dev). Los usuarios de Internet no entran por ningún lado: no hay balanceador global | [evidencia-2026-11-26/lectura-red-datos-observabilidad.txt](runbooks/evidencia-2026-11-26/lectura-red-datos-observabilidad.txt), [red/AVANCE.md](red/AVANCE.md) |
| Variables por entorno: `org_id`, `billing_account`, `environment`, `primary_region`, `dr_region`, `subnet_cidrs`, `onprem_cidrs`, `gke_node_pools`, `sql_tier`, `labels` | **Parcial** | Existen `onprem_cidrs`, `sql_tier`, `subnets` (por `subnet_cidrs`) y `billing_account`/`org_id` (solo en `1-org`, `4-projects` y el presupuesto). `environment`, `primary_region` y `dr_region` son `locals` fijos en cada raíz; `gke_node_pools` no aplica (Autopilot no tiene pools); las raíces reciben `app`, `owner` y `cost_center` por separado en vez de `labels`. Hay `terraform.tfvars.example` en las 12 raíces | `stages/*/variables.tf`, `stages/5-workloads/envs/*/main.tf` |
| Plan de trabajo: "el sprint 4 no arranca sin conectividad validada con on-premises" | **No cumplido** | Nunca se validó contra on-premises real. Contra la oficina simulada, solo el 26 nov y a medias (IP privada sí, DNS no), mucho después del sprint 4 | [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md) |
| Riesgo: retraso en permisos de organización o facturación ("lista de accesos en la semana 1; etapa 0 como primer hito") | **Parcial** | La etapa 0 sí fue el primer hito. No hay lista de accesos y el riesgo se materializó: no hay organización ni permiso de facturación (por eso el presupuesto está apagado) | [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md), [ADR 0027](adr/0027-presupuesto-con-alertas-apagado.md) |
| Riesgo: cambios manuales que generan drift ("roles de solo lectura para humanos; drift diario") | **Parcial** | Drift diario: sí (sección «Flujo del pipeline»). Solo lectura para humanos: no; una persona tiene `owner`, con alerta | [ADR 0025](adr/0025-owner-personal-con-alerta.md), [respuesta-a-drift.md](runbooks/respuesta-a-drift.md) |
| Riesgo: cuotas insuficientes ("solicitud de aumento de cuotas en el sprint 1") | **No cumplido** | No hay registro de una solicitud. La cuota limitó: 12 vCPU en total y 250 GB de SSD por región; prod se bloqueó 1 h por SSD el 25 nov y el cómputo de qa no cabe junto con dev y prod | [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md) |
| Riesgo: costos por encima del presupuesto ("presupuestos con alertas, Infracost en PR, dev apagado fuera de horario") | **No cumplido** | El presupuesto está escrito y apagado (falta un permiso de facturación); Infracost corre y se salta sin su secreto; dev **no se apaga fuera de horario**. Lo único que ayuda: lo caro de dev (LLM, Redis, Cloud Run, ILB, oficina simulada) está apagado por defecto y se enciende por PR | [ADR 0027](adr/0027-presupuesto-con-alertas-apagado.md), [ADR 0007](adr/0007-pipeline-sin-github-pro.md), deuda 7 |
| Riesgo: cambios incompatibles del proveedor ("versiones fijadas y actualización por PR") | **Cumplido** | Versiones de Terraform y del proveedor fijadas y lock versionado en cada raíz (ver «Convenciones obligatorias»). No hay Dependabot ni Renovate: la actualización sería a mano por PR | `versions.tf`, `.terraform.lock.hcl` |
| Riesgo: dependencia del proveedor de telecom para Interconnect ("arrancar con HA VPN") | **Cumplido** | Se arrancó con HA VPN, probada el 26 nov contra la oficina simulada. Interconnect no tiene código (fase posterior) | [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md) |
| Estimación de costo mensual de prod (el PDF da 1,550 a 2,900 USD/mes; dev y qa entre 30 y 50 % de prod) | **No cumplido** | No hay estimación mensual con la calculadora de Google ni comentario de Infracost. Lo único es un **ESTIMADO por hora**: 1 a 1.3 USD/h con prod arriba. Aritmética: × 730 h ≈ **730 a 950 USD/mes (ESTIMADO)**, con un prod más chico que el del PDF (Cloud SQL `db-custom-2-7680`, sin balanceador global, sin Backup and DR, sin SCC). La noche del 26 nov en dev costó menos de 1 USD (ESTIMADO, no medido con la facturación) | [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), [ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md) |

Sin fila, porque no piden nada del repositorio: se permite usar módulos oficiales de Google (no se usó ninguno: todas las fuentes son rutas locales); el acta de aceptación (no hay); el cronograma del PDF (28 sep, 10 semanas en 5 sprints de dos semanas) contra el del equipo (5 oct, 9 sprints de una semana, `CLAUDE.md` §8); la tabla de roles (la contraparte no entregó plan IP ni aprobó hitos).

### Conteo

Por estado, sobre las 108 filas de las tablas anteriores (91 en el corte anterior más 17 nuevas: Cloud Router, Persistent Disk, contenido por etapa y las 14 de «Supuestos, riesgos y costos»):

| Categoría | Cumplido | Parcial | No cumplido | Fuera (sin organización) |
|---|---|---|---|---|
| Objetivos medibles | 0 | 2 | 2 | 0 |
| Dentro del alcance | 2 | 6 | 0 | 1 |
| Componentes del datacenter | 9 | 9 | 11 | 3 |
| Estructura y estado remoto | 5 | 4 | 2 | 0 |
| Convenciones obligatorias | 5 | 1 | 0 | 0 |
| Flujo del pipeline | 4 | 2 | 0 | 0 |
| Gobierno | 1 | 1 | 3 | 0 |
| Criterios de aceptación | 2 | 3 | 3 | 0 |
| Estrategia de pruebas | 3 | 0 | 2 | 0 |
| Documentación entregable | 7 | 0 | 1 | 0 |
| Supuestos, riesgos y costos | 2 | 7 | 4 | 1 |
| **Total** | **40** | **35** | **28** | **5** |

Método: la columna de estado (la segunda de cada tabla) de las filas entre «Especificación contra entrega» y esta sección, contada con `awk -F'|'` sobre el campo 3 y `grep -oE` de las cuatro marcas en negrita, `sort | uniq -c`, también por subsección. La leyenda de estados no entra porque su marca va en el campo 2. La sección siguiente no entra en el conteo.

Cambios de estado de este corte en filas que ya existían: **uno**, el criterio "Una VM en prod alcanza un host on-premises…", de No cumplido a **Parcial**. Las 17 filas nuevas son altas, no cierres: suman 3 Cumplido, 10 Parcial, 4 No cumplido y 1 Fuera.

### Qué se podía cerrar y qué cerró la noche del 26 nov

Clasificación de la auditoría del 26 nov, hecha sobre `04f80bb` con las 50 filas Parcial o No cumplido de entonces (25 y 25, incluidos los 4 objetivos). No se recalculó con las filas nuevas.

| Clase | Qué quiere decir | Filas |
|---|---|---|
| **a** | Se puede cerrar o mejorar en dev, o con código y pruebas, sin prod ni qa ni nada irreversible | 12 |
| **b** | Necesita prod o una decisión del dueño | 27 |
| **c** | Imposible sin organización, dominio u oficina real | 11, más las 4 filas "Fuera" |

Lo que hizo la noche (07:20 a 10:10 UTC, todo en dev por PR que enciende y PR que apaga):

| Fila | Clase | Qué cambió | Estado |
|---|---|---|---|
| Una VM en prod alcanza on-premises y resuelve su DNS | b (la versión con dev, a) | Dev contra la oficina simulada: IP privada sí, DNS no (PR #159 a #164) | No cumplido → **Parcial** |
| Objetivo 2 | a | Script arreglado (PR #168) y corrida en dev: 0 activos sin administrar | Parcial (mejorado) |
| HA VPN 2 túneles y BGP; Conectividad híbrida (dos filas) | a | Túneles y BGP arriba medidos en la simulación | Parcial (evidencia nueva) |
| DNS reenvío condicional | a | Probado: la consulta sale, la respuesta no vuelve en la simulación | Parcial (evidencia nueva) |
| Memorystore; Almacenamiento y datos (dos filas) | a | Redis contra el plan del CI arreglado y probado (#158, Drift 45777491487); contraseña leída por Workload Identity | Parcial (deuda cerrada; falta prod) |
| Cloud Run; ILB; Cómputo (tres filas) | a | Re-probados en dev (PR #157 y #158) | Parcial (repite lo del 23 nov) |
| 3 sesiones de transferencia | a (mejora) | Temario propuesto (PR #162), no impartidas | No cumplido |
| `terraform destroy` en dev | b (el análisis, a) | Análisis y procedimiento (PR #161), no ejecutado | No cumplido |
| El pipeline bloquea un PR | b | Repetido con el PR #156 | Parcial |

Quedan sin hacer de la clase a: reglas por etiqueta segura, Cloud IDS (solo código), CMEK en los discos de los nodos de GKE (fila nueva de Persistent Disk; podría recrear el clúster de dev), un sufijo de Cloud SQL propio de dev, que el destroy de la conexión de PSA no falle y una prueba de tráfico del aislamiento entre entornos.

## Diferenciador: servidor LLM privado (fuera del alcance calificado)

**Qué es.** Una VM en dev (`bnt-dev-app-llm`) con Ollama sirviendo un modelo abierto chico (`llama3.2:3b`) detrás de nginx, que exige un token. Se enciende y se apaga por PR (`llm_server_enabled`). Caso de uso: [scripts/llm-explicar-plan.sh](../scripts/llm-explicar-plan.sh) le pide al modelo que explique en español un fragmento de `terraform plan` o un hallazgo de checkov, desde un pod temporal de dev. Decisión y deudas: [ADR 0015](adr/0015-servidor-llm.md).

**Por qué le importa a un banco.**

- Lo que se le pregunta al modelo **no va a ningún servicio de IA de terceros**: la llamada al modelo no sale de la red de dev. No se afirma que "nada sale de la red": el tramo de `kubectl` hasta la API de GKE pasa por Google (ADR 0015).
- La VM no tiene IP pública, es Shielded VM (arranque seguro, vTPM e integridad) y su disco va cifrado con CMEK.
- La cuenta de la VM (`bnt-dev-llm`) no tiene llaves creadas por usuarios.
- El token vive en Secret Manager (`bnt-dev-llm-token`, con CMEK). Solo la cuenta de la VM y la de la app de dev tienen `secretAccessor` sobre ese secreto. El valor también queda en el estado de Terraform (ver las deudas).
- El firewall solo deja entrar al puerto del LLM desde el rango de pods de dev; Ollama escucha solo en `127.0.0.1`.

**Lo medido el 26 nov 2026** ([prueba-llm-token-2026-11-26.md](runbooks/prueba-llm-token-2026-11-26.md) y, la última fila, [ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md)):

| Prueba | Resultado |
|---|---|
| Del merge del arreglo (PR #146, 05:19:05) al script de arranque terminado (05:24:35), reemplazando la VM | **5 min 30 s** |
| **Desde apagado** (ensayo de la demo, PR #152: merge 06:24:41 → arranque terminado 06:28:33) | **3 min 52 s**; el script del caso de uso tardó 65 s (150 tokens a 5.3 tokens/s) |
| Sin token / con token falso, desde un pod de dev | **401** / **401** |
| Con token, desde un pod de dev (`scripts/llm-explicar-plan.sh`) | Responde: **5.4 tokens/s** de respuesta (200 tokens), 19.1 tokens/s de entrada, 64 s en total |
| Puerto de Ollama directo desde un pod de dev; puerto del LLM desde fuera de la red de dev | No alcanzables |
| IP pública, Shielded VM, CMEK, llaves de usuario | Ninguna; encendido; llave `gke` de dev; 0 |
| Plan del CI con la VM encendida (`plan (workloads-dev)` del PR #146) | Pasó: la cuenta de plan sí puede refrescar la versión del secreto (el ADR 0015 temía que no) |
| **Repetido en el ensayo del video** (PR #165 encender, #166 apagar; Apply 45792174545: merge 09:27:37 → arranque terminado 09:31:31) | **3 min 54 s** desde apagado; sin token **401**, token falso **401**; `scripts/llm-explicar-plan.sh` 102 s de reloj (79.6 s en Ollama, 300 tokens a **5.5 tokens/s**). Evidencia: [llm-explicar-plan.txt](runbooks/evidencia-2026-11-26/llm-explicar-plan.txt), [ensayo-video-2026-11-26.md](runbooks/ensayo-video-2026-11-26.md) |

**El fallo y su arreglo.** El primer encendido (PR #144) falló al arrancar: nginx no pudo construir el `map` porque la línea `"Bearer <token>"` (55 caracteres) no cabía en el cubo de 64 bytes (`map_hash_bucket_size`). El PR #146 lo subió a 128, reproducido antes en local con nginx 1.22; la VM se reemplazó y arrancó. El PR #147 la volvió a apagar.

**Hallazgo de calidad.** En el plan de ejemplo, el modelo calificó como **riesgo bajo** una regla de firewall abierta a internet. En el ensayo del video (26 nov) además **inventó** que el plan desactivaba PITR, cuando lo activa. Un modelo de 3B parámetros sin GPU sirve para explicar en lenguaje llano, no para decidir riesgos: la revisión humana, checkov y Conftest siguen mandando.

**Deudas.**

| Deuda | Detalle |
|---|---|
| GPU no probada | La cuota de GPU del sandbox es 0. El módulo acepta GPU, nunca se encendió con una |
| Modelo chico | La cuota es de 12 vCPU en total; la VM va con 4 (`e2-standard-4`) |
| Cuota del clúster con la VM encendida | Quedan 2 vCPU y 20 GB de SSD libres. **Dato del 23 nov**, no vuelto a medir |
| HTTP sin TLS | El token y el texto viajan en claro dentro de la red de dev |
| Rotación del token | Pide reemplazar `random_password` y reiniciar la VM; no se ha hecho |
| Token en el estado | `random_password` y la versión del secreto quedan en el estado de `5-workloads/dev`, como la clave de la VPN |
| Sin carga concurrente | Solo se probó un usuario |

Costo: ESTIMADO ~0.13 USD por hora encendida (ADR 0015).

## Deuda

Cada fila remite al ADR que la documenta. Si no hay ADR, se dice.

| Deuda | Qué falta | ADR |
|---|---|---|
| Sin organización de GCP | `1-org`, `4-projects` y VPC Service Controls existen solo como código con pruebas simuladas (`mock_provider`). Nunca se aplicaron, están fuera de `TF_ROOTS` y sus nombres de constraints y roles no se han confirmado contra GCP. El orden de `0-bootstrap` y `1-org` es circular y la migración del sandbox a una organización no está diseñada | [0021](adr/0021-org-y-proyectos-sin-desplegar.md), [0008](adr/0008-llaves-y-secretos.md) |
| Security Command Center no medible | El objetivo 4 depende de tener organización | [0021](adr/0021-org-y-proyectos-sin-desplegar.md), [0022](adr/0022-controles-cis-que-no-se-cierran.md) |
| Sin dominio: balanceador global y Cloud Armor sin desplegar | El módulo `cloud-armor` existe y ninguna raíz lo llama. Faltan dominio y certificado. El balanceador interno de dev solo escucha en HTTP | [0009](adr/0009-computo-y-datos.md), [0018](adr/0018-alcance-de-la-fase-3.md) |
| Cloud IDS | No hay código | Sin ADR |
| HA VPN sin probar contra las oficinas | La oficina simulada (`bnt-sim-onprem-vpc`) se encendió por el pipeline el 26 nov (PR #160) y se apagó (PR #164): túneles y BGP arriba (MEDIDO). Falta la ventana con Banorte para probar contra las oficinas (pendiente 5 de `CLAUDE.md`) | Sin ADR propio. Fuente: [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md), [red/AVANCE.md](red/AVANCE.md). La clave en el estado está en [0005](adr/0005-secreto-vpn-en-estado.md) |
| Una VM no resuelve el DNS de on-premises | 26 nov: una VM de dev alcanza el host de la oficina simulada por IP privada, pero el reenvío DNS no resuelve (la respuesta no vuelve por la VPN en la simulación). Una oficina simulada con una VPC de GCP no sirve como destino del reenvío: hace falta un DNS fuera de GCP. Prod y la oficina real, sin probar | Sin ADR. Fuente: [prueba-oficina-simulada-2026-11-26.md](runbooks/prueba-oficina-simulada-2026-11-26.md), secciones 4 y 5 |
| `terraform destroy` sin huérfanos | No medido en dev; análisis y procedimiento escritos, no ejecutados (PR #161). La red de qa falla al primer destroy (peering) y la de prod deja 3 restos de PSA | Sin ADR. Fuente: [analisis-destroy-dev.md](runbooks/analisis-destroy-dev.md), [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md) |
| Clave de la VPN en el estado de Terraform | Decidido el 25 nov 2026 con deuda | [0005](adr/0005-secreto-vpn-en-estado.md) |
| Filestore sin desplegar | Solo hay módulo con pruebas simuladas. Faltan llave, API y roles, y el costo de ~250 USD/mes es ESTIMADO | [0019](adr/0019-filestore-sin-desplegar.md) |
| MIG no construido | Las cargas que necesitan VM no tienen camino | [0020](adr/0020-mig-no-se-construye.md) |
| Aprobación de prod reducida en las mediciones | Las mediciones del 24 y del 25-26 nov usaron 1 aprobación de quien lanzó. Cualquier colaborador que pueda editar variables del repo puede activar la excepción | [0007](adr/0007-pipeline-sin-github-pro.md) |
| `main` sin protección de rama y aprobación definida en un archivo del repo | Repo privado en plan gratuito: no hay environments ni revisores obligatorios. La alerta de push directo solo detecta. CODEOWNERS no tiene efecto | [0007](adr/0007-pipeline-sin-github-pro.md) (deudas 1 a 3 y 8), [0006](adr/0006-bootstrap-permanente-y-wif.md) |
| Una cuenta de servicio por etapa | Hay una de plan y una de apply para todas las etapas | [0006](adr/0006-bootstrap-permanente-y-wif.md), [0022](adr/0022-controles-cis-que-no-se-cierran.md) |
| Etiquetas de versión de los módulos | Propuesta escrita; ninguna etiqueta creada | Sin ADR. Fuente: [versionado-modulos.md](versionado-modulos.md) |
| Plan con costo (Infracost) | `infracost.yml` está en `main` (PR #111), pero sin el secreto `INFRACOST_API_KEY` cada corrida se salta | [0007](adr/0007-pipeline-sin-github-pro.md) (deudas 6 y 7) |
| Terratest y pruebas de punta a punta en organización de prueba | No existen | Sin ADR |
| Transferencia de conocimiento | Las 3 sesiones de 2 horas del PDF no se han dado. Hay temario propuesto (PR #162), sin fecha ni asistentes | Sin ADR. Fuente: [transferencia-conocimiento.md](transferencia-conocimiento.md) |
| Bóveda de Backup and DR sin CMEK | El proveedor fijado (6.50.0) no trae `encryption_config`. Además el módulo nunca se aplicó y faltan el permiso del agente sobre la llave de Cloud SQL y apagar los respaldos nativos | [0023](adr/0023-backup-and-dr-para-cloud-sql.md) |
| Discos de arranque de los nodos de Autopilot sin CMEK | Choca con la regla 4. El módulo no expone esa opción | [0009](adr/0009-computo-y-datos.md) |
| Rol `owner` de una persona | Contradice "permisos a grupos". Sin organización no hay grupos. Se queda con una alerta por uso, que ya mandó correo durante el levantamiento de prod | [0025](adr/0025-owner-personal-con-alerta.md) |
| El inventario cuenta como "sin administrar" cosas que no son manuales | **Resuelto en el script** (PR #168, 26 nov): llaves `SYSTEM_MANAGED`, funciones de fleet y objetos de GKE y Config Sync van a "administrado por Google"; las métricas de logs ya casan. En dev da 0 activos sin administrar (MEDIDO). Lo de Config Sync y fleet solo está probado con pruebas, no en vivo: con prod arriba no se ha vuelto a correr | Sin ADR. Fuente: [inventario-activos-2026-11-23.md](runbooks/inventario-activos-2026-11-23.md), "Actualización del 26 nov"; [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), sección 4 |
| Redis: permiso `redis.instances.getAuthString` de la cuenta de plan | **Resuelto y probado** el 26 nov: con el rol de `stages/0-bootstrap/redis-auth.tf` aplicado (06:40 UTC), el plan del CI del PR #158 y el Drift 45777491487 pasaron con Redis encendido. Sigue la deuda de la contraseña en el estado y Redis no está en prod | [0017](adr/0017-contrasena-de-redis-en-el-estado.md), [0018](adr/0018-alcance-de-la-fase-3.md) |
| Servidor LLM de dev | Token en el estado, HTTP sin TLS, GPU sin probar, rotación del token sin hacer. Ver «Diferenciador» | [0015](adr/0015-servidor-llm.md) |
| GitOps en prod | Ya se promovió por el pipeline y se probó un cambio de digest (25-26 nov), con la aprobación reducida a 1 persona. El costo de Config Sync no está confirmado | [0014](adr/0014-gitops-para-prod.md) |
| `container.developer` en todo el proyecto | En el sandbox la cuenta de despliegue alcanza cualquier clúster que tenga el endpoint abierto | [0013](adr/0013-despliegue-por-endpoint-dns.md) |
| La llave de firma no rota sola | Cloud KMS no rota llaves asimétricas. El runbook de rotación nunca se ensayó de punta a punta | [0011](adr/0011-binary-authorization.md) |
| Red `default` en proyectos nuevos | Hay que borrarla a mano hasta tener `compute.skipDefaultNetworkCreation` en `1-org` | [0016](adr/0016-borrar-la-red-default.md) |
| 4 controles CIS sin cumplir | 1.5, 2.2, 2.3 (retención bloqueada, escrita y apagada) y 4.11 | [0022](adr/0022-controles-cis-que-no-se-cierran.md) |
| Flow logs al 100 % en vez del 50 % del PDF | Desviación decidida por el control CIS 3.8; cuesta más logs (volumen sin medir) | Sin ADR propio. Fuente: [cis/controles.md](cis/controles.md), fila 3.8 |
| Peering en vez de Shared VPC única | Desviación decidida; la oficina no alcanza los servicios con PSA | [0001](adr/0001-peering-vs-ncc.md) |
| La DR depende de us-central1 | Artifact Registry y el keyring `common-usc1` viven solo en us-central1. Si esa región cae, el clúster de DR no podría jalar imágenes | Sin ADR. Fuente: [simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md), sección 2 |
| La réplica promovida queda sin SLA | La réplica de us-east4 es `ZONAL`. Después de una conmutación la base no tiene alta disponibilidad | Sin ADR. Fuente: [disponibilidad.md](disponibilidad.md), sección 3.2 |
| Acceso de emergencia a prod (break-glass) | Procedimiento propuesto para el sandbox; **nada se ha ensayado** | [0024](adr/0024-acceso-de-emergencia-a-prod.md), [acceso-emergencia-prod.md](runbooks/acceso-emergencia-prod.md) |
| Presupuesto con alertas de gasto | Escrito y apagado: falta un permiso sobre la cuenta de facturación | [0027](adr/0027-presupuesto-con-alertas-apagado.md) |
| 3 restos de la red de prod | La VPC vacía, el rango y la conexión de Private Service Access no se borran: Google no suelta la conexión hasta horas después de borrar Cloud SQL | Sin ADR. Fuente: [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), sección 7 |
