# Entrega: estado de los cuatro objetivos del reto

Corte del 25 de noviembre de 2026, sobre `origin/main` (commit `f59d13b`, merge del PR #107). Todas las cifras salen de un runbook, un ADR o un documento de este repositorio, enlazado en cada fila. Las horas están en UTC.

Cómo leer las tablas:

| Marca | Significado |
|---|---|
| **MEDIDO** | Se corrió en el proyecto sandbox y se registró la evidencia que se enlaza |
| **ESTIMADO** | Cuenta o suposición sin corrida que la respalde |
| **CÁLCULO** | Aritmética sobre cifras publicadas por Google (SLA). No es una medición |
| **PENDIENTE DE MEDIR** | Sigue sin dato después del levantamiento de prod del 25-26 nov |
| **NO CUMPLIDO** | Lo que falta para dar el objetivo por cumplido, y por qué |

Todo lo medido es del **sandbox**: un solo proyecto de GCP, sin organización ([ADR 0004](adr/0004-modo-sandbox.md)). Prod no está encendido de forma permanente: se levanta para medir y después se destruye ([ADR 0009](adr/0009-computo-y-datos.md)).

## Resumen

| # | Objetivo | Veredicto |
|---|---|---|
| 1 | Desplegar desde cero en menos de 90 min con un solo pipeline | **Parcial.** 22 min 32 s medidos, pero sin partir de cero en todo, con la aprobación reducida a una persona y sin la aplicación |
| 2 | Cero recursos manuales, verificado con Cloud Asset Inventory | **Parcial.** 0 sin administrar con prod arriba en lo que compara el script. La corrida ampliada en dev da 7, pero son llaves que administra Google (`SYSTEM_MANAGED`, medido el 25 nov) y el script no las distingue |
| 3 | 99.9 %, RPO ≤ 15 min, RTO ≤ 4 h | **No cumplido en disponibilidad, parcial en RPO y RTO.** El cálculo con SLA da 99.74 %; RPO y RTO se midieron solo sin carga y solo para la base |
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
| **NO CUMPLIDO** | Sigue sin compararse: peerings, Cloud NAT, la base y el usuario de Cloud SQL, las identidades de agentes, la configuración de auditoría y quién habilitó cada API (hacen falta los logs de auditoría) | [inventario-activos-2026-11-23.md](runbooks/inventario-activos-2026-11-23.md), "Actualización del 24 de noviembre" |
| **NO CUMPLIDO** | El rol `owner` de una persona contradice "permisos a grupos, nunca a personas". Sin organización no hay grupos | igual, sección "Permisos del proyecto" |
| **NO CUMPLIDO** | El objetivo habla de **producción**. El 0 vale solo para el sandbox y solo para lo que el script compara. En un proyecto nuevo hay que repetir el borrado de la red `default` hasta que exista la política `compute.skipDefaultNetworkCreation`, que va en `1-org` | [ADR 0016](adr/0016-borrar-la-red-default.md) |

| **MEDIDO** | **Inventario ampliado con prod desplegado** (dos clústeres de prod): 2159 activos, 314 recursos en el estado; permisos de proyecto 65 de 65; **permisos por recurso 0 sin administrar; reglas de firewall 0 sin administrar**. El script reporta 45 "sin administrar", ninguno creado a mano: 7 llaves `SYSTEM_MANAGED`, 8 métricas de logs creadas por Terraform, 4 funciones de fleet de GKE y 26 objetos que instala Config Sync (huecos del script) | 26 nov 2026, 01:36 a 01:40. [levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), [evidencia-2026-11-26/inventario-activos-con-prod.txt](runbooks/evidencia-2026-11-26/inventario-activos-con-prod.txt) |

## Objetivo 3: 99.9 %, RPO ≤ 15 min, RTO ≤ 4 h

| Tipo | Dato | Fecha y evidencia |
|---|---|---|
| **MEDIDO** | **RPO:** atraso máximo de la réplica de us-east4 en la hora previa, **4.5 s**; justo antes de promover, 0 s | 22 nov 2026. [simulacro-dr-2026-11-22.md](runbooks/simulacro-dr-2026-11-22.md) |
| **MEDIDO** | **RTO de la base:** promover la réplica a principal tardó **36 s** (22:38:57 a 22:39:33) | igual |
| **CÁLCULO** | Disponibilidad de la ruta de prod multiplicando los SLA publicados (pods de GKE, Cloud SQL con HA, Cloud Storage y Cloud KMS): **99.74 %**, unos 112 min de caída al mes. Variante mínima (solo GKE y Cloud SQL): **99.85 %**, unos 65 min | [disponibilidad.md](disponibilidad.md), sección 4 |
| **NO CUMPLIDO** | **99.9 %:** el cálculo queda por debajo en las dos variantes. Basta un eslabón en serie con SLA de 99.9 % para no llegar, y hay dos. La disponibilidad de un mes no se midió y no se puede medir antes del 3 dic: prod no está encendido de forma permanente y no tiene uptime check | [disponibilidad.md](disponibilidad.md), secciones 4, 6 y 7 |
| **NO CUMPLIDO** | Prod no tiene por dónde recibir clientes: no hay dominio, balanceador global, Cloud Armor ni balanceador interno en prod. La demo corre con `replicas: 1`, así que el SLA de pods en varias zonas no aplica | [disponibilidad.md](disponibilidad.md), sección 2 |
| **NO CUMPLIDO** | El RPO se midió **sin carga**: la base no recibía escrituras. Con tráfico el atraso será mayor | [simulacro-dr-2026-11-22.md](runbooks/simulacro-dr-2026-11-22.md), "Limitaciones" |
| **NO CUMPLIDO** | Los 36 s son el RTO de la base, no el de la aplicación. La aplicación no se levantó en us-east4. Desde los PR #96 y #99 existen en el código los rangos de GKE y el clúster de DR (apagado), pero nunca se aplicaron. Tampoco se probó el regreso a us-central1 | igual, y [simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md) |
| **NO CUMPLIDO** | Respaldos diarios con Backup and DR: el módulo existe y nunca se aplicó. Hoy la base usa los respaldos nativos de Cloud SQL | [ADR 0023](adr/0023-backup-and-dr-para-cloud-sql.md) |
| **ESTIMADO** | El simulacro con carga tomaría ~65 a 80 min sin contar las esperas de aprobación | [simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md), sección 5 |

**Simulacro de DR con carga, 26 nov 2026 (MEDIDO)** ([levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md), [evidencia-2026-11-26/simulacro-resultado.json](runbooks/evidencia-2026-11-26/simulacro-resultado.json))

| Dato | Valor |
|---|---|
| RTO de la aplicación arriba en us-east4 (primera 2xx) | **MEDIDO: 87.7 s** (meta 4 h: cumple) |
| RTO de la base bajo carga (primer INSERT en la promovida) | **MEDIDO: 93.6 s** (promoción de la réplica: 27.7 s) |
| Solicitudes fallidas durante la conmutación (ventana de 15 min) | **MEDIDO: 438 de 4500, 9.73 %** (0 de 4577 antes del corte). Son las solicitudes a us-east4 mientras arrancaba `demo`; no hay punto de entrada común a las dos regiones |
| RPO con escrituras en curso | **NO VÁLIDO.** 0 filas perdidas de 2350, pero el corte simulado (deshabilitar la replicación) dejó a la réplica seguir recibiendo WAL y al promover aplicó 173 filas posteriores al congelamiento. Para un RPO válido hay que cortar la red o detener la primaria (no ensayado) |
| Restauración desde Backup and DR | **PENDIENTE DE MEDIR.** No se encendió (riesgo del PITR con réplica, PR #109) ni se probó la restauración de un respaldo nativo |

## Objetivo 4: CIS sin hallazgos críticos en Security Command Center

| Tipo | Dato | Fecha y evidencia |
|---|---|---|
| **NO CUMPLIDO (no medible)** | **Security Command Center no se corrió.** Para activarlo en un proyecto, el proyecto tiene que pertenecer a una organización, y el sandbox no la tiene. Ningún resultado de esta tabla sale de sus detectores | [cis/controles.md](cis/controles.md), "Qué es y qué no es este documento"; [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md) |
| **MEDIDO** (análisis estático) | Revisión del código contra 75 controles del CIS GCP Foundation Benchmark v2.0.0. Con el código de los PR #88 a #92 y #101: **42 cumplen en el código, 6 no cumplen y 27 no aplican o no se pueden verificar en el sandbox** | 24 nov 2026. [cis/controles.md](cis/controles.md), sección 5 |
| **MEDIDO** | checkov sobre todo el repo (`scripts/verificar.sh lint`): **685 pasan, 0 fallan, 84 omitidas**. fmt y tflint sin hallazgos | 25 nov 2026, sobre `f59d13b`. Corrida hecha al escribir este documento; no está registrada en otro archivo |
| **NO CUMPLIDO** | Los 6 que no cumplen: 1.5 (cuenta de apply con roles de administrador), 1.6 y 1.8 (Service Account User a nivel de proyecto y separación de funciones), 2.2 (sink de logs con filtro), 2.3 (Bucket Lock) y 4.11 (Confidential Computing). El PR #98 trae el código de 2.3, apagado por defecto: sigue sin cumplir | [ADR 0022](adr/0022-controles-cis-que-no-se-cierran.md) |
| **NO CUMPLIDO** | "Cumple en el código" no quiere decir medido en GCP. El control 2.1 (PR #88) solo tiene efecto después de aplicar `0-bootstrap` en local. Las 8 alertas de 2.4 a 2.11 nunca se probaron provocando cada cambio | [cis/controles.md](cis/controles.md), sección 5 |
| **NO CUMPLIDO** | Que checkov pase no quiere decir que se cumpla el CIS. Ejemplo: `CKV_GCP_42` pasa y el control 1.5 no se cumple | igual, sección 1 |
| **NO CUMPLIDO** | La numeración se cotejó contra la documentación de Security Command Center (68 de 75), no contra el PDF de CIS. Los títulos son paráfrasis | igual, sección 1 |

**Nota sobre la fuente.** `cis/controles.md` se escribió cuando los PR #88 a #92 y #101 seguían abiertos. Según GitHub, los seis se fusionaron el 25 nov 2026. Por eso el conteo 42 / 6 / 27 describe lo que `main` tiene hoy **en el código**. Nada de eso está comprobado en GCP.

## Deuda

Cada fila remite al ADR que la documenta. Si no hay ADR, se dice.

| Deuda | Qué falta | ADR |
|---|---|---|
| Sin organización de GCP | `1-org`, `4-projects` y VPC Service Controls existen solo como código con pruebas simuladas (`mock_provider`). Nunca se aplicaron, están fuera de `TF_ROOTS` y sus nombres de constraints y roles no se han confirmado contra GCP. El orden de `0-bootstrap` y `1-org` es circular y la migración del sandbox a una organización no está diseñada | [0021](adr/0021-org-y-proyectos-sin-desplegar.md), [0008](adr/0008-llaves-y-secretos.md) |
| Security Command Center no medible | El objetivo 4 depende de tener organización | [0021](adr/0021-org-y-proyectos-sin-desplegar.md), [0022](adr/0022-controles-cis-que-no-se-cierran.md) |
| Sin dominio: balanceador global y Cloud Armor sin desplegar | El módulo `cloud-armor` existe y ninguna raíz lo llama. Faltan dominio y certificado. El balanceador interno de dev solo escucha en HTTP | [0009](adr/0009-computo-y-datos.md), [0018](adr/0018-alcance-de-la-fase-3.md) |
| HA VPN sin probar contra las oficinas | El código trae una oficina simulada (`bnt-sim-onprem-vpc`) para probar sin el circuito real. Falta la ventana con Banorte para probar contra las oficinas (pendiente 5 de `CLAUDE.md`) | Sin ADR propio. Fuente: [red/AVANCE.md](red/AVANCE.md). La clave en el estado está en [0005](adr/0005-secreto-vpn-en-estado.md) |
| Clave de la VPN en el estado de Terraform | Sigue abierto en `main` | [0005](adr/0005-secreto-vpn-en-estado.md) |
| Filestore sin desplegar | Solo hay módulo con pruebas simuladas. Faltan llave, API y roles, y el costo de ~250 USD/mes es ESTIMADO | [0019](adr/0019-filestore-sin-desplegar.md) |
| MIG no construido | Las cargas que necesitan VM no tienen camino | [0020](adr/0020-mig-no-se-construye.md) |
| Aprobación de prod reducida en las mediciones | La medición del objetivo 1 usó 1 aprobación de quien lanzó. Cualquier colaborador que pueda editar variables del repo puede activar la excepción | [0007](adr/0007-pipeline-sin-github-pro.md) |
| `main` sin protección de rama y aprobación definida en un archivo del repo | Repo privado en plan gratuito: no hay environments ni revisores obligatorios. La alerta de push directo solo detecta | [0007](adr/0007-pipeline-sin-github-pro.md) (deudas 1 a 3), [0006](adr/0006-bootstrap-permanente-y-wif.md) |
| Plan con costo (Infracost) | No está en `main` | [0007](adr/0007-pipeline-sin-github-pro.md) (deuda 6) |
| Bóveda de Backup and DR sin CMEK | El proveedor fijado (6.50.0) no trae `encryption_config`. Además el módulo nunca se aplicó y faltan el permiso del agente sobre la llave de Cloud SQL y apagar los respaldos nativos | [0023](adr/0023-backup-and-dr-para-cloud-sql.md) |
| Discos de arranque de los nodos de Autopilot sin CMEK | Choca con la regla 4. El módulo no expone esa opción | [0009](adr/0009-computo-y-datos.md) |
| Rol `owner` de una persona | Contradice "permisos a grupos". Sin organización no hay grupos | Sin ADR propio. Fuente: [inventario-activos-2026-11-23.md](runbooks/inventario-activos-2026-11-23.md); se menciona en [0013](adr/0013-despliegue-por-endpoint-dns.md) |
| El inventario cuenta llaves de cuentas de servicio como "sin administrar" | En la corrida ampliada salen 7 `ServiceAccountKey`. El 25 nov 2026 se midió que las 7 son `SYSTEM_MANAGED` y que no hay ninguna `USER_MANAGED`. El script no lee `keyType`: falta que clasifique las `SYSTEM_MANAGED` como de Google y deje como sin administrar solo las `USER_MANAGED`. Es deuda del script, no de la nube | Sin ADR. Fuente: [evidencia-2026-11-24/inventario-activos-dev-ampliado.txt](runbooks/evidencia-2026-11-24/inventario-activos-dev-ampliado.txt) |
| Redis: la cuenta de plan no tiene `redis.instances.getAuthString` | Con Redis encendido fallan el plan del CI y el drift. La contraseña queda en el estado y la aplicación no tiene cómo recibirla | [0017](adr/0017-contrasena-de-redis-en-el-estado.md), [0018](adr/0018-alcance-de-la-fase-3.md) |
| Servidor LLM de dev | La API de Ollama no pide autenticación. La ruta con GPU no está probada y la VM está apagada | [0015](adr/0015-servidor-llm.md) |
| GitOps nunca pasó por el pipeline | No se ha hecho la promoción por PR con aprobaciones ni un cambio de digest. El costo de Config Sync no está confirmado | [0014](adr/0014-gitops-para-prod.md) |
| `container.developer` en todo el proyecto | En el sandbox la cuenta de despliegue alcanza cualquier clúster que tenga el endpoint abierto | [0013](adr/0013-despliegue-por-endpoint-dns.md) |
| La llave de firma no rota sola | Cloud KMS no rota llaves asimétricas. El runbook de rotación nunca se ensayó de punta a punta | [0011](adr/0011-binary-authorization.md) |
| Red `default` en proyectos nuevos | Hay que borrarla a mano hasta tener `compute.skipDefaultNetworkCreation` en `1-org` | [0016](adr/0016-borrar-la-red-default.md) |
| 6 controles CIS sin cumplir | 1.5, 1.6, 1.8, 2.2, 2.3 y 4.11 | [0022](adr/0022-controles-cis-que-no-se-cierran.md) |
| La DR depende de us-central1 | Artifact Registry y el keyring `common-usc1` viven solo en us-central1. Si esa región cae, el clúster de DR no podría jalar imágenes | Sin ADR. Fuente: [simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md), sección 2 |
| La réplica promovida queda sin SLA | La réplica de us-east4 es `ZONAL`. Después de una conmutación la base no tiene alta disponibilidad | Sin ADR. Fuente: [disponibilidad.md](disponibilidad.md), sección 3.2 |
| Acceso de emergencia a prod (break-glass) | No está definido en `main` | Sin ADR en `main` |
| 3 restos de la red de prod | La VPC vacía, el rango y la conexión de Private Service Access no se borran: Google no suelta la conexión | Sin ADR. Fuente: [medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md), "Limpieza" |
