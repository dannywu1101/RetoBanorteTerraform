# Datacenter virtual en GCP con Terraform — Reto Banorte

Proyecto Integrador del Tec de Monterrey con **Banorte** como socio formador
(*Implementación de redes de área amplia y servicios distribuidos*, Gpo 502).

El entregable es **este repositorio**: Terraform capaz de levantar un datacenter
virtual completo en Google Cloud de forma repetible y auditable, sin pasos
manuales. Entrega final: **3 de diciembre de 2026**.

> **Corte de este README: 26 de noviembre de 2026, ~10:15 UTC**, sobre `main`
> en el merge del PR #169 (`e163cb7`).
> Todo corre en un **proyecto sandbox único**, sin organización de GCP. Por eso
> `1-org`, `4-projects` y VPC Service Controls existen solo como código, sin
> desplegar.

## Contenido

- [Qué hay hoy](#qué-hay-hoy)
- [Los 4 objetivos del reto](#los-4-objetivos-del-reto)
- [Novedades](#novedades)
- [Lo que sigue](#lo-que-sigue)
- [Arquitectura en un minuto](#arquitectura-en-un-minuto)
- [Estructura del repositorio](#estructura-del-repositorio)
- [Cómo desplegar desde cero](#cómo-desplegar-desde-cero)
- [Probar sin tocar GCP](#probar-sin-tocar-gcp)
- [Probar contra el sandbox](#probar-contra-el-sandbox)
- [Pipeline de CI/CD](#pipeline-de-cicd)
- [Interruptores de dev](#interruptores-de-dev)
- [Extra: servidor LLM privado](#extra-servidor-llm-privado)
- [Documentación](#documentación)
- [Reglas no negociables](#reglas-no-negociables)
- [Equipo](#equipo)

## Qué hay hoy

Cifras contadas sobre `main` (`e163cb7`) el 26 de noviembre de 2026, ~10:05 UTC.

| Qué | Cuánto |
|---|---|
| Módulos de Terraform | 24 |
| Bloques `run` de `terraform test` | 523 (más 31 pruebas de Python del script de inventario) |
| Decisiones de arquitectura (ADR) | 27 |
| Runbooks y evidencias | 24 archivos `.md` y las carpetas `evidencia-2026-11-24` y `evidencia-2026-11-26` |
| Pull requests fusionados a `main` | 150 (0 abiertos) |
| Reglas de políticas como código (Conftest) | 3 reglas, 24 casos de prueba en `policies/` |
| checkov (en local, `verificar.sh`) | 724 pasan, 0 fallan, 61 omitidas; 15 supresiones `#checkov:skip` en el código |

Estado por etapa. "Aplicado" significa desplegado en el sandbox.

| Etapa | Qué crea | Estado |
|---|---|---|
| `0-bootstrap` | Bucket de estado con CMEK, cuentas del pipeline sin llaves, Workload Identity Federation | **Aplicado.** Permanente, se aplica en local ([ADR 0006](docs/adr/0006-bootstrap-permanente-y-wif.md)) |
| `1-org` | Carpetas, grupos, políticas de organización | **Solo código** con pruebas simuladas, sin desplegar: necesita una organización de GCP ([ADR 0021](docs/adr/0021-org-y-proyectos-sin-desplegar.md)) |
| `2-security` | Llaves KMS por entorno, secretos, Binary Authorization, repositorios de imágenes | **Aplicado** por el pipeline ([ADR 0008](docs/adr/0008-llaves-y-secretos.md)) |
| `3-networks` | Hub, spokes, firewall, DNS, HA VPN, Cloud Armor | `shared` y `dev` **aplicados**. `qa` y `prod` se levantan para medir y se destruyen |
| `4-projects` | Un proyecto por entorno y el perímetro de VPC Service Controls | **Solo código** con pruebas simuladas, sin desplegar ([ADR 0021](docs/adr/0021-org-y-proyectos-sin-desplegar.md)) |
| `5-workloads` | GKE Autopilot, Cloud SQL, bucket de datos | `dev` **aplicado**. `prod` se levantó por el pipeline el 25-26 nov (con clúster de DR y GitOps) y se destruyó. `qa` existe como código, nunca aplicado |
| `6-observability` | Logs centrales con CMEK, alertas (incluida la de uso del `owner`), tablero | **Aplicado** ([ADR 0010](docs/adr/0010-observabilidad.md), [ADR 0025](docs/adr/0025-owner-personal-con-alerta.md)). El presupuesto con alertas está en código y apagado ([ADR 0027](docs/adr/0027-presupuesto-con-alertas-apagado.md)) |
| CI/CD | 8 workflows de GitHub Actions | **Encendido** para 5 raíces ([ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)) |

Hoy en la nube (26 nov, ~10:10 UTC): dev (red, clúster GKE con el pod `demo`,
Cloud SQL), hub, seguridad y observabilidad. prod y qa destruidos; de la red de
prod quedan los 3 restos de Private Service Access. 0 VMs. LLM, Redis, Cloud
Run, balanceador interno, oficina simulada, clúster de DR, GitOps y Backup and
DR **apagados** (los cinco primeros se encendieron y apagaron por PR la noche
del 26 nov).

## Los 4 objetivos del reto

Resumen. El detalle con cada cifra marcada como medida, estimada o calculada
está en [docs/ENTREGA.md](docs/ENTREGA.md).

| # | Objetivo | Estado | Evidencia |
|---|---|---|---|
| 1 | Plataforma completa desde cero en menos de 90 min con un solo pipeline | **Parcial.** Medido el 24 nov: 73 recursos de dev, qa y prod en **una corrida** del pipeline, 22 min 32 s de reloj. El 25-26 nov prod se volvió a levantar por el pipeline (red, cómputo y datos, DR y GitOps). En los dos casos la aprobación se redujo a 1 persona, y `0-bootstrap`, KMS y la red base no partieron de cero ([límites](#tiempos-medido-y-estimado)) | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md), [levantamiento de prod, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md) |
| 2 | Cero recursos creados a mano en producción | **Parcial.** Con el script arreglado (PR #168), en dev el 26 nov: **0 activos sin administrar** y 1 objeto de Kubernetes fuera de Terraform (la ServiceAccount `app/app`, que crea con `kubectl` el script del LLM). Con prod arriba solo se midió antes del arreglo (45 "sin administrar", ninguno creado a mano). Solo vale en el sandbox | [ensayo del 26 nov](docs/runbooks/ensayo-video-2026-11-26.md), [levantamiento de prod](docs/runbooks/levantamiento-prod-2026-11-25.md#4-inventario-ampliado-con-prod-paso-d), [inventario](docs/runbooks/inventario-activos-2026-11-23.md) |
| 3 | 99.9 %, RPO ≤ 15 min, RTO ≤ 4 h | **RTO cumple; RPO sin medición válida; 99.9 % no se alcanza en el cálculo.** Simulacro con carga del 26 nov: RTO de la app 87.7 s, de los datos 93.6 s. El RPO de ese simulacro **no es válido** (ver la tabla de tiempos). El RPO sin carga del 22 nov fue 4.5 s. El cálculo con los SLA publicados da **99.74 %** (cálculo, no medición) | [levantamiento de prod](docs/runbooks/levantamiento-prod-2026-11-25.md#5-simulacro-de-dr-con-carga-paso-c), [simulacro sin carga](docs/runbooks/simulacro-dr-2026-11-22.md), [disponibilidad](docs/disponibilidad.md) |
| 4 | CIS GCP Foundations sin hallazgos críticos en Security Command Center | **Sin medir en SCC** (necesita organización). En el código, tras el PR #121: 44 controles cumplen, 4 no cumplen (1.5, 2.2, 2.3 y 4.11) y 27 no aplican o no se pueden verificar en el sandbox. checkov con 0 fallas y políticas de Conftest en cada PR | [controles CIS](docs/cis/controles.md), [ADR 0022](docs/adr/0022-controles-cis-que-no-se-cierran.md) |

## Novedades

**Noche del 26 nov (07:20 a 10:10 UTC, PR #156 a #169).** Todo en dev, con un PR
que enciende y otro que apaga; al final quedó como estaba
([ensayo](docs/runbooks/ensayo-video-2026-11-26.md)).

| Tema | Qué cambió | PR |
|---|---|---|
| Fase 3 re-probada | Redis con TLS y la contraseña **leída de Secret Manager por el pod** (Workload Identity); Cloud Run y balanceador interno 200 con token / 403 sin token. **Redis contra el plan del CI: arreglado y probado** (plan del #158 y Drift 45777491487 en verde con Redis encendido). Script `scripts/prueba-fase3.sh` | #157, #158, #169 |
| Oficina simulada | Encendida por primera vez, con DNS y host de prueba y una sonda en dev: túneles y BGP arriba; **dev alcanza la oficina por IP privada**; el **reenvío DNS no resuelve** (la respuesta no vuelve; causa en el [runbook](docs/runbooks/prueba-oficina-simulada-2026-11-26.md)) | #159, #160, #163, #164, #167 |
| Inventario | El script separa lo que administra Google y casa las métricas de logs: en dev, **0 activos sin administrar** | #168 |
| Políticas | PR de demostración #156 (bucket público) en rojo por Conftest a los 24 s y por checkov; cerrado sin fusionar | #156 |
| LLM | Encendido desde apagado en 3 min 54 s, 401 sin token, 5.5 tokens/s; el modelo explicó mal el plan (inventó que desactivaba PITR) | #165, #166 |
| Documentación | [Análisis de `terraform destroy` en dev](docs/runbooks/analisis-destroy-dev.md) (no ejecutado) y [temario de transferencia](docs/transferencia-conocimiento.md) (no impartido) | #161, #162 |

Lo fusionado del 25 al 26 de noviembre de 2026 antes de esa noche (PR #108 a #148), por tema.

| Tema | Qué cambió | PR |
|---|---|---|
| Prod por el pipeline | Red, cómputo y datos, clúster de DR y GitOps levantados por el workflow Apply; **GitOps promovido por PR** y cambio de digest medido (37 s hasta el pod nuevo). Después se apagó y se destruyó ([evidencia](docs/runbooks/levantamiento-prod-2026-11-25.md)) | #121, #125, #129, #131, #132 |
| Simulacro de DR con carga | **Ejecutado** el 26 nov: RTO de la app 87.7 s y de los datos 93.6 s; RPO no válido por cómo se simuló el corte | #108, #118, #132 |
| Restauración de respaldo | Respaldo nativo de Cloud SQL de dev restaurado a una instancia nueva en 15 min 34 s ([evidencia](docs/runbooks/prueba-restauracion-respaldo-2026-11-26.md)) | #145 |
| Políticas como código | Workflow **Políticas**: `conftest` sobre el plan en JSON de cada raíz (bucket público, Shielded VM, etiquetas). Rechazó el PR de demostración #143 ([runbook](docs/runbooks/politicas-como-codigo.md)) | #142 |
| Costo | Workflow **Infracost** en cada PR. Hoy **se salta**: falta el secreto `INFRACOST_API_KEY` ([ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md), deuda 7). Presupuesto con alertas, apagado y sin poder aplicarse todavía ([ADR 0027](docs/adr/0027-presupuesto-con-alertas-apagado.md)) | #111, #140 |
| Respaldos | Backup and DR conectado a Cloud SQL de prod, **apagado** (variable del repo `PROD_BACKUP_DR`; [ADR 0023](docs/adr/0023-backup-and-dr-para-cloud-sql.md), propuesta) | #109 |
| Seguridad | Service Account User por cuenta y no de proyecto (CIS 1.6 y 1.8); alerta de uso del `owner` personal ([ADR 0025](docs/adr/0025-owner-personal-con-alerta.md)); acceso de emergencia a prod ([ADR 0024](docs/adr/0024-acceso-de-emergencia-a-prod.md), nunca ensayado); contraseña de Redis en Secret Manager y rol de plan para leerla (probado con Redis encendido la noche del 26 nov); cierre del [ADR 0005](docs/adr/0005-secreto-vpn-en-estado.md) | #112, #113, #119, #120, #121, #123 |
| Imagen | La imagen demo pasa el escaneo de Trivy: el Build vuelve a estar en verde | #114, #115, #124 |
| LLM privado (extra) | Token de acceso con nginx y Secret Manager; caso de uso "explicar un plan o un hallazgo de checkov"; probado y apagado ([evidencia](docs/runbooks/prueba-llm-token-2026-11-26.md)) | #122, #136, #144, #146, #147, #148 |
| Documentación | [Diagramas](docs/diagramas.md), [versionado de módulos](docs/versionado-modulos.md) (propuesta), [ADR 0026 de regiones](docs/adr/0026-regiones.md), runbooks de [alta de una aplicación](docs/runbooks/alta-proyecto-aplicacion.md) y de [respuesta a drift](docs/runbooks/respuesta-a-drift.md), `CODEOWNERS` (GitHub no lo aplica en plan gratuito), [ENTREGA](docs/ENTREGA.md) | #116, #117, #133 a #135, #137 a #139, #141 |

Antes del 25 nov: dev, qa y prod en una corrida del pipeline (24 nov, PR #73);
`1-org` y `4-projects` como código (PR #74 a #83); controles CIS (PR #80 a
#101); Fase 3 aplicada, probada y apagada en dev (PR #58 a #67); Cloud Asset
Inventory (PR #42 a #48); Binary Authorization, build firmado y despliegue a dev
(22 nov, ADR 0011 a 0014).

## Lo que sigue

No hay pull requests abiertos al escribir esto. Pendiente, nada de esto está
hecho:

1. Repetir la ruta de prod con las **4 aprobaciones** de personas distintas a
   quien lanza (todas las mediciones usaron 1 autoaprobada).
2. Un **RPO válido**: cortar la red de la réplica o detener de verdad la
   primaria durante el simulacro (no ensayado).
3. Restaurar un respaldo **en prod** y probar Backup and DR encendido.
4. Correr el inventario arreglado (PR #168) con prod arriba: lo de Config
   Sync y fleet solo está probado con pruebas.
5. Probar el reenvío DNS contra un DNS **fuera de GCP** (la oficina real, con
   la ventana de Banorte): una VPC simulada no sirve como destino
   ([runbook](docs/runbooks/prueba-oficina-simulada-2026-11-26.md)).
6. Verificar CMEK en los discos de arranque de GKE en un despliegue real.
   En dev, coordinar el cambio porque podría requerir recrear el clúster.
7. Poner el secreto `INFRACOST_API_KEY` y dar el permiso de facturación para el
   presupuesto.
8. Borrar los 3 restos de la red de prod (Private Service Access).
9. Decidir si se ejecuta el [destroy de dev](docs/runbooks/analisis-destroy-dev.md)
   e impartir las [3 sesiones de transferencia](docs/transferencia-conocimiento.md).

Hecho la noche del 26 nov: el rol de plan para Redis quedó probado con Redis
encendido, y el script de inventario ya distingue lo que administra Google.

**Fuera de alcance por ahora (deuda conocida)**

- Security Command Center y VPC Service Controls desplegados (falta organización).
- Balanceador global con Cloud Armor (falta dominio) y HTTPS en el balanceador
  interno; punto de entrada común a las dos regiones (por eso fallaron el
  9.73 % de las solicitudes en el simulacro).
- El rol `owner` de una persona: se queda, con alerta ([ADR 0025](docs/adr/0025-owner-personal-con-alerta.md)).
- Protección de la rama `main` y environments con revisores (plan gratuito de
  GitHub, [ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)): un PR en rojo
  no impide fusionar. En el plan gratuito con repo privado no hay forma de
  impedirlo; solo con GitHub Pro/Team o haciendo público el repositorio
  (decisión del dueño).

## Configuración de componentes opcionales

Estos cambios se pueden planear localmente por raíz con un archivo `terraform.tfvars`. En GitHub Actions, cada variable de repositorio de la tabla recibe un objeto JSON y se aplica a la misma raíz en CI, Políticas, Apply y Drift.

| Raíz | Variable de GitHub | Parámetros |
|---|---|---|
| `shared` | `TF_SHARED_INPUTS` | `onprem_dns_domain`, `onprem_dns_servers`, `onprem_cidrs` y parámetros de VPN compatibles con el [ejemplo del hub](stages/3-networks/envs/shared/terraform.tfvars.example) |
| `observability` | `TF_OBSERVABILITY_INPUTS` | `budget_enabled`, `billing_account`, `budget_monthly_amount`. La cuenta de facturación debe otorgar acceso a las identidades de plan y apply. |
| `workloads-dev` | `TF_WORKLOADS_DEV_INPUTS` | `filestore_enabled`, `gke_boot_disk_cmek_enabled`, `ilb_https_certificates` |
| `prod` (red) | `TF_NETWORK_PROD_INPUTS` | `ids_reserve_range`, `ids_enabled` |
| `workloads-prod` | `TF_WORKLOADS_PROD_INPUTS` | `public_ingress` con `domain` y `zonal_neg_ids`, y `compute_mig_image` |

- **VPN real.** Acordar la configuración BGP y el retorno de `35.199.192.0/19` con la oficina. `vpn_shared_secret_id` recibe la referencia de Secret Manager. La identidad que planifica también debe poder leer el valor cuando se habilite la VPN real. Antes de usar la clave real en el pipeline de PR, resolver el acceso a la clave y al estado descrito en el [ADR 0005](docs/adr/0005-secreto-vpn-en-estado.md).
- **Filestore en dev.** Aplicar los permisos de `0-bootstrap` y la llave regional de `2-security` antes de habilitar `filestore_enabled`. La instancia usa la conexión Private Service Access de dev y exporta `filestore_export_path`.
- **CMEK de arranque de GKE.** Las raíces de QA y prod lo configuran por defecto para clústeres nuevos. En dev queda apagado para evitar un reemplazo no programado. Revisar el plan antes de habilitarlo en un clúster existente.
- **HTTPS interno en dev.** Con Cloud Run y el balanceador habilitados, proporcionar certificados regionales de Certificate Manager y permiso a la cuenta de apply para usarlos. Indicar sus IDs en `ilb_https_certificates`. Con certificados configurados, se usa el listener HTTPS.
- **HTTPS público en prod.** Establecer `PROD_PUBLIC_NEG_ENABLED=true` en GitHub para que Build incluya el [Service para NEGs](app/demo/standalone-neg.yaml) en el paquete. Promover el digest en prod con Config Sync. Para agregar el backend de DR, desplegar allá la app y el mismo Service. Leer los nombres y zonas de la anotación `cloud.google.com/neg-status`, configurar los IDs zonales en `public_ingress.zonal_neg_ids` y apuntar el registro A del dominio a `public_ingress_ip`. El certificado se activa después de propagar el DNS. El balanceador usa Cloud Armor y puede enviar tráfico a backends saludables de ambas regiones. La promoción de Cloud SQL sigue el [runbook de conmutación](docs/runbooks/conmutacion-dr.md). Para retirar el ingreso, aplicar primero con `public_ingress = null`. Después retirar el Service para que GKE pueda borrar los NEGs.

- **Cloud IDS en prod.** Aplicar primero el permiso de `0-bootstrap`. La raíz de red de prod habilita la API de IDS en el proyecto del spoke. Con `ids_reserve_range=true` se agrega `10.30.224.0/20` a la conexión Private Service Access. Con `ids_enabled=true` también se espeja el tráfico de las subredes de cargas a un endpoint por región. Para retirar los endpoints, desactivar `ids_enabled` primero y conservar el rango hasta confirmar que el productor lo liberó.
- **MIG de prod.** `compute_mig_image` recibe el ID de una imagen endurecida que sirve `GET /healthz` en el puerto 8080. El grupo privado regional usa CMEK, Shielded VM, autorreparación y autoescalado. GKE sigue sirviendo la aplicación demo.
- **Disponibilidad de prod.** El balanceador público crea un uptime check HTTPS de un minuto en Cloud Monitoring. Iniciar el periodo de medición cuando el certificado esté activo y los backends estén listos.
- **Security Command Center.** Después de activar SCC en la organización, `scripts/medir-scc.sh ID_ORGANIZACION [UBICACION]` cuenta hallazgos activos críticos y altos, incluidos los silenciados. Correrlo para cada ubicación configurada y usar el reporte del benchmark para verificar la cobertura CIS.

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
        Cloud NAT propio            Cloud NAT propio           DR en us-east4 10.30.16.0/20
                                                               (réplica y clúster de DR)
```

- **Hub-and-spoke con VPC peering.** dev, qa y prod no se hablan entre sí ([ADR 0001](docs/adr/0001-peering-vs-ncc.md)).
- **Cloud NAT en cada spoke**, no en el hub ([ADR 0002](docs/adr/0002-nat-por-spoke.md)).
- **us-central1 primaria, us-east4 para DR** ([ADR 0026](docs/adr/0026-regiones.md)).
- **Todo privado y cifrado con llaves propias** (CMEK, rotación de 90 días).
- **Solo imágenes firmadas** en GKE y Cloud Run (Binary Authorization).
- **Sin llaves de cuentas de servicio**: el pipeline entra por Workload Identity Federation.

Diagramas Mermaid de lo construido (arquitectura, red, prod en dos regiones y
pipeline): [docs/diagramas.md](docs/diagramas.md). Más detalle:
[plan de IPs](docs/red/plan-ip.md), [diagrama de red](docs/red/diagrama-red.md)
y [avance de red](docs/red/AVANCE.md).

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
  6-observability/         logs, alertas, tablero, presupuesto           (pipeline: observability)
policies/                  reglas de Conftest (Rego) y sus pruebas
app/demo/                  aplicación de ejemplo que el Build firma y despliega
app/drill/                 herramientas del simulacro de DR con carga
docs/adr/                  decisiones de arquitectura
docs/runbooks/             procedimientos y evidencias de las mediciones
docs/red/                  plan de IPs, diagrama y avance
docs/cis/                  controles CIS contra el código
scripts/                   verificar.sh · demo-build.sh · inventario-activos.sh · simulacro-* · llm-explicar-plan.sh · prueba-fase3.sh
.github/workflows/         ci · politicas · infracost · apply · build · drift · push-directo · drill-images
.github/CODEOWNERS         dueños por área (GitHub no lo aplica en plan gratuito)
.claude/agents/            subagentes del equipo para Claude Code
```

Cada módulo trae su `README.md` (entradas y salidas), un ejemplo en `examples/`
y pruebas en `tests/`. Hoy las raíces llaman a los módulos por ruta relativa,
no por etiqueta; la propuesta está en
[docs/versionado-modulos.md](docs/versionado-modulos.md) y no se ha creado
ninguna etiqueta.

## Cómo desplegar desde cero

Guía para levantar la plataforma en un proyecto de GCP **nuevo**, en el orden
en que hay que hacerlo. Resumen para la entrega: [docs/ENTREGA.md](docs/ENTREGA.md).

> **Nunca se ha hecho de punta a punta en un proyecto nuevo.** El sandbox se
> armó por partes: primero con estado local y después migrado al bucket
> ([runbook](docs/runbooks/migrar-estado.md)). Esta guía junta ese camino con
> lo que el pipeline hace hoy. Cada tiempo dice si es **medido** (con su
> runbook y su fecha) o **estimado**.

### Tiempos: medido y estimado

**Infraestructura**

| Paso | Cómo | Tiempo | Tipo | Fuente |
|---|---|---|---|---|
| `0-bootstrap`: aplicar, mover su estado y poner las variables | Local | unos 25 min | **Estimado** (lo dice el runbook; nunca se cronometró) | [migrar-estado](docs/runbooks/migrar-estado.md) |
| `2-security` desde cero (KMS, Binary Authorization, repositorios) | Pipeline | sin dato | **No medido**: las llaves de KMS no se pueden borrar, así que nunca se recreó | — |
| `3-networks/shared` (hub) desde cero | Pipeline | sin dato | **No medido**: el hub nunca se destruyó | — |
| `3-networks/dev` desde cero | Pipeline | sin dato | **No medido**. Referencia: la red de qa, mismo módulo, 1 min 36 s | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| `6-observability` desde cero | Pipeline | sin dato | **No medido** | — |
| `5-workloads/dev` (14 recursos: GKE, bucket, cuentas; sin Cloud SQL) | Pipeline | 4 min 34 s a 7 min 36 s (job `workloads-dev`, 3 corridas); 4 min 53 s el 23 nov; el 22 nov la corrida entera tardó 5 min 58 s | **Medido**. Lo que varía es el clúster | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md), [completa, 23 nov](docs/runbooks/medicion-completa-2026-11-23.md), [pipeline, 22 nov](docs/runbooks/medicion-pipeline-2026-11-22.md) |
| `5-workloads/dev` con el servidor LLM (18 recursos; sin Cloud SQL) | Pipeline | 8 min 1 s (corrida completa: 9 min 15 s) | **Medido** | [pipeline, 23 nov](docs/runbooks/medicion-pipeline-2026-11-23.md) |
| Cloud SQL de dev desde cero | Pipeline | sin dato | **No medido**. Referencia: el de prod con HA, 3 min 36 s y 3 min 37 s | [levantamiento, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md) |
| `3-networks/qa` (20 recursos) | Pipeline | 1 min 36 s | **Medido** | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| `5-workloads/qa` | Pipeline | sin dato | **No medido**: existe como código, nunca se ha aplicado | — |
| **Red de prod (22 recursos)** | Pipeline | **1 min 9 s** | **Medido** el 25 nov (los 3 restos de PSA ya existían). El 24 nov: 21 recursos en 1 min 8 s | [levantamiento, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md) |
| **Cómputo y datos de prod (19 recursos: GKE, Cloud SQL con HA, réplica en us-east4)** | Pipeline | **11 min 21 s** (GKE 7 min 38 s; Cloud SQL con HA 3 min 37 s; réplica 7 min 31 s) | **Medido** el 25 nov. El 24 nov: 18 recursos en 11 min 28 s | [levantamiento, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md) |
| **Clúster de DR en us-east4 + GitOps (14 recursos)** | Pipeline | **5 min 5 s** (clúster de DR 4 min 18 s) | **Medido** el 25-26 nov (corrida 45721979484) | [levantamiento, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md) |
| Aprobaciones de prod | Personas | 50 s y 52 s (24 nov); 1 min 16 s, 10 min 6 s y 51 s (25-26 nov) | **Medido**, siempre con 1 sola persona que además lanzó la corrida | [una corrida](docs/runbooks/medicion-una-corrida-2026-11-24.md), [levantamiento](docs/runbooks/levantamiento-prod-2026-11-25.md) |
| Tramo dev + qa hasta pedir la primera aprobación de prod | Pipeline | 7 min 48 s a 10 min 40 s (3 corridas) | **Medido** el 24 nov | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| dev + qa + prod (73 recursos), con prod aplicado en local | Pipeline + local | 20 min 21 s | **Medido** el 23 nov | [completa, 23 nov](docs/runbooks/medicion-completa-2026-11-23.md) |
| **dev + qa + prod en una corrida (73 recursos)** | Pipeline | **22 min 32 s de reloj; 20 min 50 s de máquina** | **Medido** el 24 nov, con los límites de abajo | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |
| Destruir prod (en local) | Local | clústeres de prod y de DR 4 min 56 s cada uno, en paralelo; base principal 1 min 21 s | **Medido** el 26 nov | [levantamiento, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md#7-destrucción-y-limpieza) |
| **Todo desde cero en un proyecto nuevo** | Pipeline + local | cerca de 40 min de máquina | **Estimado**; solo un proyecto nuevo lo confirma | [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) |

**Aplicación, recuperación y extra**

| Paso | Tiempo | Tipo | Fuente |
|---|---|---|---|
| Build con el clúster sin nodo (construir, escanear, firmar, desplegar en dev, publicar paquete) | 4 min 0 s | **Medido** el 23 nov | [pipeline, 23 nov](docs/runbooks/medicion-pipeline-2026-11-23.md) |
| Build con el pod ya corriendo | 51 s a 1 min 9 s (3 corridas) | **Medido** el 23 nov (sin runbook propio) | `scripts/demo-build.sh` |
| GitOps en prod aplicado en local: del inicio a la app corriendo | unos 10 min | **Medido** el 23 nov, en local | [GitOps en prod, 23 nov](docs/runbooks/prueba-gitops-prod-2026-11-23.md) |
| **Cambio de digest en prod por GitOps** (PR #129) | Apply de 18 s y **37 s** desde el fin del Apply hasta el pod nuevo listo | **Medido** el 26 nov | [levantamiento, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md#3-cambio-de-digest-paso-b) |
| Primera sincronización de GitOps en prod | sin dato válido | **No válido**: quedó 1 h bloqueada por cuota de SSD | igual, sección 2 |
| **Simulacro con carga: RTO de la aplicación** (primera respuesta 2xx en us-east4) | **87.7 s** | **Medido** el 26 nov | [levantamiento, sección 5](docs/runbooks/levantamiento-prod-2026-11-25.md#5-simulacro-de-dr-con-carga-paso-c) |
| **Simulacro con carga: RTO de los datos** (primer INSERT en la réplica promovida) | **93.6 s** (la promoción sola, 27.7 s) | **Medido** el 26 nov | igual |
| Simulacro con carga: solicitudes fallidas en la ventana de 15 min | 438 de 4500 (9.73 %); 0 antes del corte | **Medido** el 26 nov | igual |
| **Simulacro con carga: RPO** | 0 filas perdidas de 2350 | **NO VÁLIDO**: deshabilitar la replicación dejó a la réplica seguir recibiendo WAL y al promover aplicó 173 filas posteriores al corte | igual |
| Simulacro sin carga: RPO y promoción de la réplica | 4.5 s y 36 s | **Medido** el 22 nov | [simulacro de DR, 22 nov](docs/runbooks/simulacro-dr-2026-11-22.md) |
| **Restaurar un respaldo nativo de Cloud SQL** (dev, a una instancia nueva) | **15 min 34 s** la restauración; antes, 9 min 20 s para crear la instancia destino | **Medido** el 26 nov. Se compararon bases y usuarios, no filas. Sin PITR, sin otra región, sin prod, sin Backup and DR | [restauración, 26 nov](docs/runbooks/prueba-restauracion-respaldo-2026-11-26.md) |
| **Servidor LLM listo** (del merge del PR al modelo descargado) | **5 min 30 s** | **Medido** el 26 nov, desde el merge del arreglo (PR #146); el primer intento falló por un error de nginx | [LLM con token, 26 nov](docs/runbooks/prueba-llm-token-2026-11-26.md) |
| Simulacro con carga completo | unos 65 a 80 min sin las esperas de aprobación | **Estimado** | [simulacro con carga](docs/runbooks/simulacro-dr-con-carga.md) |
| Costo con prod arriba | unos 1 a 1.3 USD por hora | **Estimado** | [levantamiento, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md#costo) |

La medición de 73 recursos y el levantamiento de prod **no son un "desde
cero"**. Sus límites:

1. La aprobación se redujo a 1 persona que además lanzó la corrida
   (`PROD_MIN_APPROVALS=1` y `PROD_ALLOW_SELF_APPROVAL=true`). No demuestra el
   flujo con 2 aprobaciones de personas distintas.
2. 3 recursos de la red de prod (VPC vacía, rango y conexión de Private
   Service Access) ya existían al empezar: Google no los suelta tras borrar
   Cloud SQL.
3. `0-bootstrap`, KMS, la red del hub y de dev, Cloud SQL de dev y
   observabilidad ya existían.
4. El 24 nov no se desplegó la aplicación. El 25-26 nov sí (por GitOps), pero
   en otra corrida.

### 1. Requisitos

**En GCP**

- Un proyecto con **cuenta de facturación** ligada. En el sandbox no hay
  organización ([ADR 0004](docs/adr/0004-modo-sandbox.md)).
- Una persona con rol **`owner`** del proyecto, solo para el primer apply de
  `0-bootstrap`. Después todo entra por Workload Identity Federation, sin
  llaves. Ese `owner` personal se queda, con una alerta cada vez que se usa
  ([ADR 0025](docs/adr/0025-owner-personal-con-alerta.md)).
- Cuotas: el sandbox tiene 12 vCPU en total y 250 GB de SSD por región.
  **Para levantar prod hay que destruir antes el clúster de dev y quitar
  `workloads-dev` de `TF_ROOTS`** (quitarla sola no borra nada: solo evita que
  el siguiente Apply lo vuelva a crear). Autopilot puede dejar un nodo de dev
  vivo aunque la demo esté en 0 réplicas, y ese nodo bloqueó 1 h a Config Sync
  el 25 nov. El servidor LLM usa 4 de las 12 vCPU: no cabe junto con prod.
- **Sin probar en un proyecto nuevo:** si el primer apply falla porque una API
  base no está habilitada, hay que habilitarla a mano y documentarlo como
  excepción (regla 6). Los agentes de servicio de Google pueden tardar en
  existir: el 25 nov el Apply falló una vez al dar un permiso al de Backup and
  DR y pasó al relanzarlo.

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
| Conftest | **0.71.1** (la del CI, fijada con SHA-256 en `.github/actions/setup-conftest`) | `scripts/verificar.sh` (paso de políticas) y el workflow Políticas |
| gcloud | Sin versión fijada (en la máquina del equipo, 592.0.0) | Credenciales y comprobaciones |
| gh | Sin versión fijada (en la máquina del equipo, 2.61.0) | Variables y workflows |
| kubectl | Sin versión fijada (en la máquina del equipo, 1.32.2) | Revisar el clúster de dev y usar el LLM |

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
permisos de Backup and DR (`stages/0-bootstrap/backup-dr.tf`) o el rol de plan
para Redis (`stages/0-bootstrap/redis-auth.tf`) hay que aplicarlos en local
**antes** de fusionar lo que los use.

### 3. Variables del repositorio

Ninguna es secreta: son nombres e IDs. Los workflows de infraestructura no usan
secretos de GitHub; el único secreto opcional es `INFRACOST_API_KEY` (sin él,
Infracost se salta). Aquí van los nombres; los valores salen de las salidas de
Terraform.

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

Cinco variables más **solo existen durante una medición o un simulacro** en
el sandbox, y se borran al terminar:

| Variable | Qué hace |
|---|---|
| `PROD_MIN_APPROVALS` | Baja las aprobaciones de prod (por defecto 2) |
| `PROD_ALLOW_SELF_APPROVAL` | `true` deja aprobar a quien lanzó la corrida |
| `PROD_SQL_NAME_SUFFIX` | Sufijo del nombre de Cloud SQL de prod: un nombre borrado queda bloqueado unos 7 días. Ya se usaron vacío, `b`, `c` y `d` |
| `PROD_DNS_ENDPOINT` | `true` abre el endpoint DNS (con IAM) de los clústeres de prod ([ADR 0013](docs/adr/0013-despliegue-por-endpoint-dns.md)) |
| `PROD_BACKUP_DR` | `true` conecta Backup and DR a Cloud SQL de prod ([ADR 0023](docs/adr/0023-backup-and-dr-para-cloud-sql.md)). **Nunca encendida**: hay un riesgo abierto con el PITR y la réplica (PR #109) |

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
Para sumar una aplicación de negocio nueva (cuenta, base, bucket, imágenes y
camino a prod), ver [alta de una aplicación](docs/runbooks/alta-proyecto-aplicacion.md)
(nunca ensayado con una segunda aplicación).

### 5. Encender el pipeline y crecer `TF_ROOTS`

**`TF_ROOTS` sin definir vale `["shared","dev"]`**, sin `security`. Las redes
no leen `security`, así que esa corrida pasaría, pero no crearía las llaves de
KMS, y después `observability` y `workloads-*` fallarían al leerlas.
Defínela siempre de forma explícita.

En un proyecto nuevo, los planes del CI de una raíz fallan mientras no exista
el estado de la raíz de la que lee. Por eso conviene crecer la lista por
tandas y lanzar el Apply a mano en cada una. Es lo que se deduce de los
workflows; **no se ha probado en un proyecto nuevo**.

```bash
gh variable set TF_ROOTS --body '["security"]'
```

```bash
gh workflow run apply.yml
```

| Tanda | `TF_ROOTS` | Qué crea |
|---|---|---|
| 1 | `["security"]` | Llaves KMS por entorno, secretos, Binary Authorization y los repositorios de imágenes y de configuración |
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

1. Destruye antes el clúster de dev (en local) y quita `"workloads-dev"` de
   `TF_ROOTS` para que el Apply no lo recree (cuota de SSD; ver Requisitos).
2. Agrega `"prod"` y `"workloads-prod"` a `TF_ROOTS` y pon `PROD_APPROVERS`.
   **Ojo:** con `prod` en `TF_ROOTS`, fusionar *cualquier* PR que dispare el
   Apply levanta prod con lo que haya en `main` (pasó con el PR #121).
3. Lanza el Apply. Prod va en **dos etapas** en la misma corrida: red, y luego
   cómputo y datos. Cada una tiene su plan y su aprobación
   ([ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)).
4. Cada etapa abre un issue. Se aprueba comentando `approve`. Hacen falta 2
   aprobaciones de `PROD_APPROVERS` por etapa, y quien lanzó la corrida no
   cuenta: **desde cero son 4 aprobaciones de dos personas distintas a quien
   lanza.** Ese flujo completo **no se ha probado**; todas las mediciones
   usaron 1 aprobación autoaprobada.
5. Una etapa sin cambios no pide aprobación. El issue caduca a las **6 horas**
   y cancela el resto de la corrida.

Medido el 25-26 nov: red 22 recursos en 1 min 9 s; cómputo y datos 19 en
11 min 21 s; clúster de DR + GitOps 14 en 5 min 5 s
([levantamiento](docs/runbooks/levantamiento-prod-2026-11-25.md)).

**Para quitar prod del sandbox**, en local (tres pasos a mano):

1. Aplicar `5-workloads/envs/prod` con `deletion_protection=false` (el
   pipeline lo crea protegido).
2. Si hubo simulacro: sacar del estado la réplica promovida (Terraform la
   recrearía) y borrarla con `gcloud`; sacar del estado el usuario IAM de la
   base si tiene objetos con permisos.
3. Destruir `5-workloads/envs/prod` y luego `3-networks/envs/prod`. Quedan 3
   restos de la red (VPC vacía, rango y conexión de Private Service Access) que
   Google no suelta.

Detalle en la [limpieza del 26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md#7-destrucción-y-limpieza).

**Interruptores de prod.** Dos van por pull request, en
`stages/5-workloads/envs/prod/variables.tf`:

| Variable | Por defecto | Qué hace |
|---|---|---|
| `gitops_package_digest` | `null` | Digest del paquete de manifiestos que Config Sync aplica en prod |
| `dr_cluster_enabled` | `false` | Clúster de DR en us-east4. Se encendió el 25 nov (PR #125) y se apagó (PR #131) |

Otros dos **solo** se cambian con una variable del repositorio: el workflow
Apply exporta siempre su valor (`false` si la variable no existe), así que un
PR que cambie el valor por defecto no tiene efecto en el pipeline.

| Variable de Terraform | Variable del repo | Qué hace |
|---|---|---|
| `dns_endpoint_external_access` | `PROD_DNS_ENDPOINT` | Endpoint DNS (con IAM) de los clústeres de prod |
| `backup_dr_enabled` (en `backup.tf`) | `PROD_BACKUP_DR` | Backup and DR para Cloud SQL de prod; nunca encendido |

Acceso de emergencia a prod fuera del pipeline (break-glass): [ADR 0024](docs/adr/0024-acceso-de-emergencia-a-prod.md)
y [runbook](docs/runbooks/acceso-emergencia-prod.md), **nunca ensayado**.

Los interruptores de dev están en [Interruptores de dev](#interruptores-de-dev).

### 7. Build y GitOps

- **Build** (`build.yml`) corre al cambiar `app/**` o a mano. Construye la
  imagen de `app/demo`, la sube, la escanea con Trivy (falla con críticas),
  firma el digest para Binary Authorization, la despliega en dev por el
  endpoint DNS de GKE y publica el paquete de manifiestos para prod
  ([ADR 0012](docs/adr/0012-artifact-registry-y-build.md),
  [ADR 0013](docs/adr/0013-despliegue-por-endpoint-dns.md)). Necesita las
  cuatro variables de `2-security`. `scripts/demo-build.sh` lo lanza y lo
  sigue.
- **Prod no se despliega desde el Build.** Promover a prod es un pull request
  que pone el digest publicado en `gitops_package_digest`. Config Sync lo jala
  y Binary Authorization bloquea cualquier imagen sin firma
  ([ADR 0014](docs/adr/0014-gitops-para-prod.md)). **Hecho por el pipeline el
  25-26 nov:** el PR #125 promovió el primer paquete y el PR #129 cambió el
  digest (37 s hasta el pod nuevo); una imagen sin firma quedó bloqueada por
  etiqueta y por digest ([evidencia](docs/runbooks/levantamiento-prod-2026-11-25.md#2-gitops-paso-a)).
- **Imágenes del simulacro** (`drill-images.yml`), solo a mano: copia y firma
  las imágenes que usa el [simulacro de DR con carga](docs/runbooks/simulacro-dr-con-carga.md).
  Corrió el 25 nov (corrida 45719180728, en verde) antes del simulacro del
  26 nov.

## Probar sin tocar GCP

No hace falta cuenta ni credenciales: las pruebas usan un proveedor simulado.

Requisitos: Terraform `>= 1.9`, `tflint`, `checkov` y `conftest` (versiones en
[Requisitos](#1-requisitos)).

Todo (formato, validación, pruebas, tflint, checkov y las pruebas de las
políticas; tarda unos minutos):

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

Solo el formato y las pruebas de las reglas de `policies/` (`conftest fmt
--check` y `conftest verify`):

```bash
./scripts/verificar.sh politicas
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

### Evaluar las políticas contra un plan real

Lo mismo que hace el workflow Políticas, con credenciales de solo lectura
([runbook](docs/runbooks/politicas-como-codigo.md)):

```bash
terraform plan -lock=false -out=/tmp/plan.tfplan
```

```bash
terraform show -json /tmp/plan.tfplan > /tmp/plan.json
```

```bash
conftest test -p policies /tmp/plan.json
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

Desde el PR #168 separa lo que administra Google (llaves `SYSTEM_MANAGED`,
fleet, objetos de GKE y Config Sync). En dev el 26 nov dio 0 activos sin
administrar y 1 objeto de Kubernetes (`app/app`, creado con `kubectl` por
`scripts/llm-explicar-plan.sh`): con `--estricto` todavía saldría con 1.

### Entrar al clúster de dev

El endpoint por IP del plano de control está cerrado a internet (0 redes
autorizadas). En dev está abierto el **endpoint DNS**, protegido con IAM
([ADR 0013](docs/adr/0013-despliegue-por-endpoint-dns.md)); es el que usan el
Build y `scripts/llm-explicar-plan.sh`:

```bash
gcloud container clusters get-credentials bnt-dev-app-gke --region us-central1 --dns-endpoint
```

La otra vía es abrir tu IP (`/32`) de forma temporal con
`master_authorized_cidrs`, por pull request; el procedimiento está en la
[prueba de Binary Authorization](docs/runbooks/prueba-binary-authorization-2026-11-22.md).

Ver el pod de la demo:

```bash
kubectl -n app get pods
```

Apagarlo para no gastar (el siguiente Build lo vuelve a encender):

```bash
kubectl -n app scale deployment/demo --replicas=0
```

### Si el Drift sale en rojo

Rojo con issue `Drift detectado en <raíz>` es drift; rojo sin issue es un error
del plan. Qué hacer en cada caso: [respuesta a drift](docs/runbooks/respuesta-a-drift.md)
(la ruta "revertir con Apply" nunca se ha ensayado).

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
| **CI** (`ci.yml`) | En cada pull request | `verificar.sh` (incluye checkov y las pruebas de Conftest) y comenta el plan de cada raíz |
| **Políticas** (`politicas.yml`) | En cada pull request | Por cada raíz de `TF_ROOTS`: `terraform plan` con la cuenta de solo lectura, `terraform show -json` y `conftest test -p policies` (bucket público, Shielded VM, etiquetas). Independiente del CI: corre aunque checkov falle. Rechazó el PR de demostración #143 ([runbook](docs/runbooks/politicas-como-codigo.md)) |
| **Infracost** (`infracost.yml`) | En cada pull request | Comenta la diferencia de costo mensual. No toca GCP. **Hoy se salta con un aviso**: falta el secreto `INFRACOST_API_KEY` |
| **Apply** (`apply.yml`) | Al fusionar a `main` (cambios en `stages/2-security`, `3-networks`, `5-workloads`, `6-observability` o `modules/`) o a mano | Aplica `security` → `observability` y `shared` → `dev` → `workloads-dev` → `qa` → `workloads-qa` → prod en dos etapas, con aprobación |
| **Build** (`build.yml`) | Al cambiar `app/**` o a mano | Construye, sube, escanea con Trivy (falla con críticas), firma por digest, despliega en dev y publica el paquete de GitOps. En verde desde el 25 nov (PR #115 y #124) |
| **Drift** (`drift.yml`) | Diario, 13:00 UTC (GitHub lo retrasa: se vio arrancar entre las 19:52 y las 00:28 UTC) | Planea las raíces y abre un issue si algo cambió fuera de Terraform ([runbook](docs/runbooks/respuesta-a-drift.md)) |
| **Push directo a main** (`push-directo.yml`) | En cada push a `main` | Alerta si alguien se saltó el pull request; reintenta antes de dar un merge por push directo |
| **Imágenes del simulacro** (`drill-images.yml`) | Solo a mano | Copia a Artifact Registry las imágenes públicas del simulacro de DR con carga y las firma. Usado para el simulacro del 26 nov |

- Qué raíces recorre lo decide la variable del repositorio `TF_ROOTS`. Hoy:
  `["security","observability","shared","dev","workloads-dev"]`. qa y prod
  solo se encienden para una medición.
- Prod pide 2 aprobaciones por etapa. El repositorio es privado en plan
  gratuito, sin protección de rama ni environments: la aprobación se hace con
  un issue ([ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)). Por lo
  mismo, **un PR en rojo (checkov o Políticas) no impide fusionar**: GitHub no
  bloquea el botón.
- **Promover a prod** es un pull request que pone un digest en
  `gitops_package_digest` ([ADR 0014](docs/adr/0014-gitops-para-prod.md)).

Tiempos medidos del pipeline: ver [Tiempos](#tiempos-medido-y-estimado).

## Interruptores de dev

Lo que cuesta mientras existe está **apagado por defecto**. Se enciende o se
apaga con un pull request que cambie el valor en
`stages/5-workloads/envs/dev/variables.tf` (salvo `enable_onprem_simulation`,
que está en `stages/3-networks/envs/shared/vpn-variables.tf`); el pipeline crea
o borra el recurso.

| Variable | Qué enciende | Estado | Costo |
|---|---|---|---|
| `llm_server_enabled` | VM privada con Ollama detrás de nginx con token | Apagado. Probado el 23 nov y, con token, el 26 nov (dos veces) ([Extra](#extra-servidor-llm-privado)) | Cerca de 0.13 USD por hora (estimado) |
| `redis_enabled` | Memorystore (Redis) privado con TLS y contraseña | Apagado. **Aplicado, probado y apagado** en dev (PR #58 y #59; crear 4 min 5 s) y otra vez el 26 nov (PR #157 y #158): contraseña leída de Secret Manager por el pod, y el plan del CI y el Drift en verde con Redis encendido ([ADR 0017](docs/adr/0017-contrasena-de-redis-en-el-estado.md)). Se prueba con `scripts/prueba-fase3.sh` | Estimado, sin verificar: 0.05 USD por hora |
| `run_image_digest` | Cloud Run interno con la imagen demo firmada (`null` = apagado) | Apagado. **Aplicado, probado y apagado** en dev (PR #60, #64 y #67; crear 11 s) y re-probado el 26 nov (PR #157 y #158): 200 con token, 403 sin token ([ADR 0018](docs/adr/0018-alcance-de-la-fase-3.md)) | Escala a cero |
| `ilb_enabled` | Balanceador interno delante de Cloud Run (exige `run_image_digest`) | Apagado. **Aplicado, probado y apagado** en dev (PR #65 y #67) y re-probado el 26 nov: 200 con token, 403 sin token por la IP privada. Solo HTTP ([ADR 0018](docs/adr/0018-alcance-de-la-fase-3.md)) | Sin estimar |
| `enable_onprem_simulation` (en `3-networks/envs/shared`) | Oficina simulada `bnt-sim-onprem-vpc` con HA VPN y BGP hacia el hub, DNS 192.168.0.53 y host 192.168.0.10 | Apagado. Encendido y apagado el 26 nov (PR #160 y #164): túneles y BGP arriba, IP privada sí, DNS por reenvío no ([runbook](docs/runbooks/prueba-oficina-simulada-2026-11-26.md)) | ESTIMADO ~0.25 USD los 52 min encendida |
| `onprem_probe_enabled` | VM sonda en dev que hace ping, DNS y HTTP hacia la oficina (exige `enable_onprem_simulation`) | Apagado. Encendida con la oficina el 26 nov; deja `PRUEBA-ONPREM` en la consola serie | Incluido arriba |

Lo demás de la Fase 3: **Filestore** queda como módulo sin desplegar
([ADR 0019](docs/adr/0019-filestore-sin-desplegar.md)) y **no se construye un
MIG** ([ADR 0020](docs/adr/0020-mig-no-se-construye.md)).

Límites del sandbox (fijos): 12 vCPU en total y 250 GB de SSD por región.

## Extra: servidor LLM privado

**Fuera del alcance del reto**, pensado como diferenciador
([ADR 0015](docs/adr/0015-servidor-llm.md)): un modelo de lenguaje que corre
**dentro** de la red de dev, para que lo que se le pregunta no salga a un
servicio externo. Caso de uso: explicar en español un fragmento de `terraform
plan` o un hallazgo de checkov (`scripts/llm-explicar-plan.sh`).

- VM `bnt-dev-app-llm` con Ollama (`llama3.2:3b`), sin IP pública, Shielded
  VM, disco con CMEK y cuenta propia sin llaves.
- nginx delante de Ollama exige un token guardado en Secret Manager. El token
  se lee dentro de un pod de dev por Workload Identity y nunca llega a la
  máquina del operador.
- Medido el 26 nov ([evidencia](docs/runbooks/prueba-llm-token-2026-11-26.md)):
  401 sin token y con token falso; Ollama directo y el acceso desde fuera de la
  red de dev, no alcanzables; con token responde a **5.4 tokens/s** (sin GPU).
  Repetido en el [ensayo](docs/runbooks/ensayo-video-2026-11-26.md): 401 / 401
  y 5.5 tokens/s.
- **No decide riesgos:** en la prueba, el modelo calificó como riesgo bajo una
  regla de firewall abierta a internet, y en el ensayo inventó que el plan
  desactivaba PITR (lo activa). Sirve para explicar; mandan la revisión
  humana, checkov y Conftest.
- Deuda: sin TLS (HTTP dentro de la red de dev), sin rotación del token
  probada, sin GPU (cuota 0) y sin carga concurrente.

### Encenderlo para una demo

1. Pull request que ponga `default = true` en `llm_server_enabled`
   (`stages/5-workloads/envs/dev/variables.tf`). Al fusionarlo, el Apply lo
   crea (`workloads-dev` está en `TF_ROOTS`).
2. Esperar unos **4 min** (medido el 26 nov desde apagado: 3 min 52 s y
   3 min 54 s del merge al arranque terminado; reemplazando la VM, 5 min 30 s). Usa 4 de las 12 vCPU: no lo enciendas con prod arriba.
3. Credenciales del clúster de dev por su endpoint DNS (protegido con IAM;
   no hace falta abrir una IP) y correr el ejemplo:

```bash
gcloud container clusters get-credentials bnt-dev-app-gke --region us-central1 --dns-endpoint
```

```bash
./scripts/llm-explicar-plan.sh
```

```bash
./scripts/llm-explicar-plan.sh --ejemplo checkov
```

4. **Apagarlo después:** pull request que vuelva a poner `default = false`.
   Cuesta cerca de 0.13 USD por hora mientras existe (estimado).

## Documentación

- **Entrega:** [docs/ENTREGA.md](docs/ENTREGA.md), estado de los cuatro
  objetivos con cada cifra marcada como medida, estimada o calculada.
- **Diagramas:** [docs/diagramas.md](docs/diagramas.md) (Mermaid: arquitectura,
  red, prod en dos regiones y pipeline).
- **Controles CIS:** [docs/cis/controles.md](docs/cis/controles.md).
  **Disponibilidad:** [docs/disponibilidad.md](docs/disponibilidad.md).
- **Versionado de módulos (propuesta):** [docs/versionado-modulos.md](docs/versionado-modulos.md).
- **Transferencia de conocimiento:** [docs/transferencia-conocimiento.md](docs/transferencia-conocimiento.md),
  temario de 3 sesiones (no impartidas).

**Decisiones (ADR).** Índice completo en [docs/adr/](docs/adr/README.md).

| Tema | ADR |
|---|---|
| Red y regiones | [0001](docs/adr/0001-peering-vs-ncc.md) hub-and-spoke · [0002](docs/adr/0002-nat-por-spoke.md) NAT por spoke · [0003](docs/adr/0003-rangos-reservados.md) rangos · [0016](docs/adr/0016-borrar-la-red-default.md) red `default` · [0026](docs/adr/0026-regiones.md) regiones |
| Sandbox y pipeline | [0004](docs/adr/0004-modo-sandbox.md) modo sandbox · [0006](docs/adr/0006-bootstrap-permanente-y-wif.md) bootstrap y WIF · [0007](docs/adr/0007-pipeline-sin-github-pro.md) pipeline sin GitHub Pro |
| Llaves, secretos y acceso | [0008](docs/adr/0008-llaves-y-secretos.md) CMEK · [0005](docs/adr/0005-secreto-vpn-en-estado.md) clave de la VPN · [0017](docs/adr/0017-contrasena-de-redis-en-el-estado.md) contraseña de Redis · [0024](docs/adr/0024-acceso-de-emergencia-a-prod.md) acceso de emergencia (propuesta) · [0025](docs/adr/0025-owner-personal-con-alerta.md) `owner` personal con alerta |
| Cómputo y datos | [0009](docs/adr/0009-computo-y-datos.md) GKE y Cloud SQL · [0015](docs/adr/0015-servidor-llm.md) servidor LLM · [0018](docs/adr/0018-alcance-de-la-fase-3.md) alcance de la Fase 3 · [0019](docs/adr/0019-filestore-sin-desplegar.md) Filestore · [0020](docs/adr/0020-mig-no-se-construye.md) MIG |
| Imágenes y despliegue | [0011](docs/adr/0011-binary-authorization.md) firma · [0012](docs/adr/0012-artifact-registry-y-build.md) build · [0013](docs/adr/0013-despliegue-por-endpoint-dns.md) despliegue a dev · [0014](docs/adr/0014-gitops-para-prod.md) GitOps para prod |
| Operación | [0010](docs/adr/0010-observabilidad.md) observabilidad · [0022](docs/adr/0022-controles-cis-que-no-se-cierran.md) controles CIS que no se cierran · [0023](docs/adr/0023-backup-and-dr-para-cloud-sql.md) Backup and DR (propuesta) · [0027](docs/adr/0027-presupuesto-con-alertas-apagado.md) presupuesto (código apagado; falta un permiso de facturación) |
| Organización | [0021](docs/adr/0021-org-y-proyectos-sin-desplegar.md) `1-org` y `4-projects` sin desplegar |

**Procedimientos**

- [Migrar el estado y encender el pipeline](docs/runbooks/migrar-estado.md)
- [Políticas como código (OPA/Conftest)](docs/runbooks/politicas-como-codigo.md)
- [Responder a un aviso de drift](docs/runbooks/respuesta-a-drift.md) (la ruta de revertir nunca se ha ensayado)
- [Dar de alta una aplicación nueva](docs/runbooks/alta-proyecto-aplicacion.md) (nunca ensayado con una segunda aplicación)
- [Acceso de emergencia a prod](docs/runbooks/acceso-emergencia-prod.md) (nunca ejecutado)
- [Cargar el secreto de la VPN](docs/runbooks/cargar-secreto-vpn.md)
- [Conmutación a DR](docs/runbooks/conmutacion-dr.md)
- [Simulacro de DR con carga](docs/runbooks/simulacro-dr-con-carga.md) (ejecutado el 26 nov; resultado en el levantamiento de prod)
- [Rotar la llave de firma](docs/runbooks/rotar-llave-firma.md) (sin ensayar de punta a punta)
- [Aplicar `1-org` y `4-projects`](docs/runbooks/aplicar-org-y-proyectos.md) (nunca ejecutado: falta organización)
- [`terraform destroy` en dev](docs/runbooks/analisis-destroy-dev.md) (análisis y procedimiento; nunca ejecutado)

**Evidencias**

- [Ensayo de las escenas del video, 26 nov](docs/runbooks/ensayo-video-2026-11-26.md): verificar, CI, políticas, Apply, Drift, Build, Binary Authorization, Fase 3, inventario y LLM
- [Oficina simulada: IP privada sí, DNS por reenvío no, 26 nov](docs/runbooks/prueba-oficina-simulada-2026-11-26.md)
- [Levantamiento de prod, GitOps, cambio de digest, inventario y simulacro con carga, 25-26 nov](docs/runbooks/levantamiento-prod-2026-11-25.md) (con su [carpeta de evidencia](docs/runbooks/evidencia-2026-11-26/))
- [Restauración de un respaldo de Cloud SQL en dev, 26 nov](docs/runbooks/prueba-restauracion-respaldo-2026-11-26.md)
- [Servidor LLM privado con token, 26 nov](docs/runbooks/prueba-llm-token-2026-11-26.md)
- [Simulacro de DR sin carga, 22 nov](docs/runbooks/simulacro-dr-2026-11-22.md)
- [Prueba de Binary Authorization, 22 nov](docs/runbooks/prueba-binary-authorization-2026-11-22.md)
- [Prueba de GitOps en prod (en local), 23 nov](docs/runbooks/prueba-gitops-prod-2026-11-23.md)
- Mediciones del pipeline: [22 nov](docs/runbooks/medicion-pipeline-2026-11-22.md), [23 nov](docs/runbooks/medicion-pipeline-2026-11-23.md), [completa, 23 nov](docs/runbooks/medicion-completa-2026-11-23.md) y [una corrida, 24 nov](docs/runbooks/medicion-una-corrida-2026-11-24.md) (con su [carpeta de evidencia](docs/runbooks/evidencia-2026-11-24/))
- [Inventario de activos, 23, 24 y 26 nov](docs/runbooks/inventario-activos-2026-11-23.md)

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
