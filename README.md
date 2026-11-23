# Datacenter virtual en GCP con Terraform — Reto Banorte

Proyecto Integrador del Tec de Monterrey con **Banorte** como socio formador
(*Implementación de redes de área amplia y servicios distribuidos*, Gpo 502).

El entregable es **este repositorio**: Terraform capaz de levantar un datacenter
virtual completo en Google Cloud de forma repetible y auditable, sin pasos
manuales. Entrega final: **3 de diciembre de 2026**.

> **Corte de este README: 23 de noviembre de 2026.**
> Todo corre en un **proyecto sandbox único**, sin organización de GCP. Por eso
> `1-org`, `4-projects` y VPC Service Controls no están desplegados.

## Contenido

- [Qué hay hoy](#qué-hay-hoy)
- [Los 4 objetivos del reto](#los-4-objetivos-del-reto)
- [Novedades](#novedades)
- [En curso y lo que sigue](#en-curso-y-lo-que-sigue)
- [Arquitectura en un minuto](#arquitectura-en-un-minuto)
- [Estructura del repositorio](#estructura-del-repositorio)
- [Probar sin tocar GCP](#probar-sin-tocar-gcp)
- [Probar contra el sandbox](#probar-contra-el-sandbox)
- [Pipeline de CI/CD](#pipeline-de-cicd)
- [Interruptores de dev](#interruptores-de-dev)
- [Documentación](#documentación)
- [Reglas no negociables](#reglas-no-negociables)
- [Equipo](#equipo)

## Qué hay hoy

Cifras contadas sobre `main` el 23 de noviembre de 2026.

| Qué | Cuánto |
|---|---|
| Módulos de Terraform | 18 |
| Bloques `run` de `terraform test` | 306 |
| Decisiones de arquitectura (ADR) | 20 |
| Runbooks y evidencias | 11 |
| Pull requests fusionados | 52 |
| checkov | 541 pasan, 0 fallan, 72 omitidas |

Estado por etapa. "Aplicado" significa desplegado en el sandbox.

| Etapa | Qué crea | Estado |
|---|---|---|
| `0-bootstrap` | Bucket de estado con CMEK, cuentas del pipeline sin llaves, Workload Identity Federation | **Aplicado.** Permanente, se aplica en local ([ADR 0006](docs/adr/0006-bootstrap-permanente-y-wif.md)) |
| `1-org` | Carpetas, grupos, políticas de organización | **No existe.** Necesita una organización de GCP |
| `2-security` | Llaves KMS por entorno, secreto de la VPN, Binary Authorization, repositorios de imágenes | **Aplicado** por el pipeline ([ADR 0008](docs/adr/0008-llaves-y-secretos.md)) |
| `3-networks` | Hub, spokes, firewall, DNS, HA VPN, Cloud Armor | `shared` y `dev` **aplicados**. `qa` y `prod` con código y pruebas; se levantan para medir y se destruyen |
| `4-projects` | Un proyecto por entorno | **No existe.** Necesita una organización de GCP |
| `5-workloads` | GKE Autopilot, Cloud SQL, bucket de datos | `dev` **aplicado**. `prod` con código y pruebas; se levanta para simulacros. No existe `qa` |
| `6-observability` | Logs centrales con CMEK, 4 alertas, tablero | **Aplicado** ([ADR 0010](docs/adr/0010-observabilidad.md)) |
| CI/CD | 5 workflows de GitHub Actions | **Encendido** para 5 raíces ([ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md)) |

## Los 4 objetivos del reto

| # | Objetivo | Estado | Evidencia |
|---|---|---|---|
| 1 | Plataforma completa desde cero en menos de 90 min con un solo pipeline | **Parcial.** Medido: 73 recursos de dev, qa y prod en 20 min 21 s. Prod se aplicó en local, no por el pipeline, y `0-bootstrap`, KMS y la red base no partieron de cero | [medición completa](docs/runbooks/medicion-completa-2026-11-23.md) |
| 2 | Cero recursos creados a mano en producción | **Parcial.** Medido en el sandbox con dev: 0 activos sin administrar. Falta repetirlo con prod desplegado | [inventario de activos](docs/runbooks/inventario-activos-2026-11-23.md) |
| 3 | 99.9 %, RPO ≤ 15 min, RTO ≤ 4 h | **Simulacro hecho.** Medido: RPO 4.5 s, promoción de la réplica en us-east4 en 36 s, prod levantado en 15 min. Sin carga real | [simulacro de DR](docs/runbooks/simulacro-dr-2026-11-22.md) |
| 4 | CIS GCP Foundations sin hallazgos críticos en Security Command Center | **Sin medir en SCC.** Lo que hay: checkov con 0 fallas y 14 supresiones justificadas en el código | `scripts/verificar.sh` |

## Novedades

Lo más reciente primero. Todo del 23 de noviembre de 2026 salvo donde se indica.

| PR | Qué cambió |
|---|---|
| #56 | Pruebas del cableado del balanceador interno: red, subred, subred proxy-only y backend. Comprobadas por mutación |
| #55 | **ADR 0018 a 0020:** alcance de la Fase 3, Filestore sin desplegar y por qué no hay MIG. Decisiones del equipo, sin respuesta de Banorte |
| #54 | **Balanceador interno conectado en dev, apagado.** Va delante de Cloud Run con un NEG serverless. Solo HTTP: no hay certificado ni dominio |
| #52 | **Cloud Run conectado en dev, apagado.** La imagen demo firmada como servicio interno; se enciende con un digest |
| #51 | **Memorystore conectado en dev, apagado.** Encenderlo es un PR. La contraseña de Redis queda en el estado ([ADR 0017](docs/adr/0017-contrasena-de-redis-en-el-estado.md)) |
| #49, #50 | Roles del pipeline, llaves KMS, agentes y APIs para Memorystore y Cloud Run |
| #47, #48 | Cuenta de servicio por defecto de Compute Engine deshabilitada. El inventario queda en **0 activos sin administrar** |
| #42 – #46 | Cloud Asset Inventory: API, runbook, script `inventario-activos.sh` y borrado de la red `default` ([ADR 0016](docs/adr/0016-borrar-la-red-default.md)) |
| #39 – #41, #45 | Build más robusto: reintentos al comprobar la firma y al publicar el paquete, script `demo-build.sh`, acciones en Node 24 |
| #33 – #36 | Módulos de la Fase 3: `memorystore`, `filestore`, `cloud-run`, `internal-lb` |
| #31 | GitOps probado contra un clúster real de prod ([evidencia](docs/runbooks/prueba-gitops-prod-2026-11-23.md)) |
| #28 | El pipeline levanta prod en dos etapas (red; luego cómputo y datos), cada una con plan y 2 aprobaciones |
| #23, #25 | Servidor LLM privado en dev: probado y apagado ([ADR 0015](docs/adr/0015-servidor-llm.md)) |
| 22 nov | Binary Authorization, repositorio de imágenes, build que firma, despliegue a dev y GitOps para prod (ADR [0011](docs/adr/0011-binary-authorization.md) a [0014](docs/adr/0014-gitops-para-prod.md)) |

## En curso y lo que sigue

**En curso**

- **Los tres servicios de la Fase 3 ya están conectados en dev y apagados** (Memorystore, Cloud Run y balanceador interno). **Ninguno se ha aplicado todavía**: solo tienen pruebas con proveedor simulado.
- **El alcance de la Fase 3 ya está escrito** ([ADR 0018](docs/adr/0018-alcance-de-la-fase-3.md)): Filestore queda como módulo sin desplegar por costo ([0019](docs/adr/0019-filestore-sin-desplegar.md)) y no se construye un MIG ([0020](docs/adr/0020-mig-no-se-construye.md)). Son decisiones del equipo, sin respuesta de Banorte.

**Lo que sigue**

1. Aplicar Memorystore, Cloud Run y el balanceador en dev, uno a la vez, probarlos desde un pod y apagarlos.
2. Medir el objetivo 1 en **una sola corrida del pipeline** con dev, qa y prod, y repetir el inventario de activos con prod arriba.
3. `1-org` y `4-projects` como código con pruebas simuladas, sin desplegar.

**Fuera de alcance por ahora (deuda conocida)**

- Aplicación en us-east4 y simulacro con carga real.
- Respaldos con Backup and DR.
- Cómputo de qa.
- Acceso de emergencia a prod.
- Balanceador global con Cloud Armor (falta dominio) y VPC Service Controls (falta organización).
- Autenticación del servidor LLM, rol `owner` personal, escaneo de vulnerabilidades e Infracost.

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
modules/                   18 módulos reutilizables, sin estado propio
  red         network-hub  network-spoke  firewall  dns  hybrid-connectivity  cloud-armor  internal-lb
  seguridad   kms  binary-authorization  artifact-registry
  cómputo     gke  cloud-run  config-sync  llm-server
  datos       cloud-sql  storage  memorystore  filestore
stages/                    raíces desplegables, cada una con su estado
  0-bootstrap/             estado remoto, cuentas del pipeline, WIF      (en local)
  2-security/              llaves, secretos, firma de imágenes           (pipeline: security)
  3-networks/envs/         shared → dev, qa, prod                        (pipeline: shared, dev, qa, prod)
  5-workloads/envs/        dev, prod                                     (pipeline: workloads-dev, workloads-prod)
  6-observability/         logs, alertas, tablero                        (pipeline: observability)
app/demo/                  aplicación de ejemplo que el Build firma y despliega
docs/adr/                  decisiones de arquitectura
docs/runbooks/             procedimientos y evidencias de las mediciones
docs/red/                  plan de IPs, diagrama y avance
scripts/                   verificar.sh · demo-build.sh · inventario-activos.sh
.github/workflows/         ci · apply · build · drift · push-directo
.claude/agents/            subagentes del equipo para Claude Code
```

Cada módulo trae su `README.md` (entradas y salidas), un ejemplo en `examples/`
y pruebas en `tests/`.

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
| **Apply** | Al fusionar a `main` | Aplica `security` → `shared` y `observability` → `dev` → `workloads-dev` → `qa` → prod en dos etapas, con aprobación |
| **Build** | Al cambiar `app/demo` o a mano | Construye, sube, firma por digest, despliega en dev y publica el paquete de GitOps |
| **Drift** | Diario, 7:00 de Ciudad de México | Planea las raíces y avisa si algo cambió fuera de Terraform |
| **Push directo a main** | En cada push a `main` | Alerta si alguien se saltó el pull request |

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
| dev + qa + prod (73 recursos) | 20 min 21 s | [medición completa](docs/runbooks/medicion-completa-2026-11-23.md) |

## Interruptores de dev

Lo que cuesta mientras existe está **apagado por defecto**. Se enciende o se
apaga con un pull request que cambie el valor en
`stages/5-workloads/envs/dev/variables.tf`; el pipeline crea o borra el recurso.

| Variable | Qué enciende | Estado | Costo |
|---|---|---|---|
| `llm_server_enabled` | VM privada con Ollama | Apagado. Probado el 23 nov | Cerca de 0.13 USD por hora |
| `redis_enabled` | Memorystore (Redis) privado con TLS y contraseña | Apagado. **Nunca aplicado** | Estimado, sin verificar: 0.05 USD por hora |
| `run_image_digest` | Cloud Run interno con la imagen demo firmada (`null` = apagado) | Apagado. **Nunca aplicado** | Escala a cero |
| `ilb_enabled` | Balanceador interno delante de Cloud Run (exige `run_image_digest`) | Apagado. **Nunca aplicado** | Sin estimar |

Límites del sandbox (fijos): 12 vCPU y 250 GB de SSD.

## Documentación

**Decisiones (ADR).** Índice completo en [docs/adr/](docs/adr/README.md).

| Tema | ADR |
|---|---|
| Red | [0001](docs/adr/0001-peering-vs-ncc.md) hub-and-spoke · [0002](docs/adr/0002-nat-por-spoke.md) NAT por spoke · [0003](docs/adr/0003-rangos-reservados.md) rangos · [0016](docs/adr/0016-borrar-la-red-default.md) red `default` |
| Sandbox y pipeline | [0004](docs/adr/0004-modo-sandbox.md) modo sandbox · [0006](docs/adr/0006-bootstrap-permanente-y-wif.md) bootstrap y WIF · [0007](docs/adr/0007-pipeline-sin-github-pro.md) pipeline sin GitHub Pro |
| Llaves y secretos | [0008](docs/adr/0008-llaves-y-secretos.md) CMEK · [0005](docs/adr/0005-secreto-vpn-en-estado.md) clave de la VPN · [0017](docs/adr/0017-contrasena-de-redis-en-el-estado.md) contraseña de Redis |
| Cómputo y datos | [0009](docs/adr/0009-computo-y-datos.md) GKE y Cloud SQL · [0015](docs/adr/0015-servidor-llm.md) servidor LLM · [0018](docs/adr/0018-alcance-de-la-fase-3.md) alcance de la Fase 3 · [0019](docs/adr/0019-filestore-sin-desplegar.md) Filestore · [0020](docs/adr/0020-mig-no-se-construye.md) MIG |
| Imágenes y despliegue | [0011](docs/adr/0011-binary-authorization.md) firma · [0012](docs/adr/0012-artifact-registry-y-build.md) build · [0013](docs/adr/0013-despliegue-por-endpoint-dns.md) despliegue a dev · [0014](docs/adr/0014-gitops-para-prod.md) GitOps para prod |
| Operación | [0010](docs/adr/0010-observabilidad.md) observabilidad |

**Procedimientos**

- [Migrar el estado y encender el pipeline](docs/runbooks/migrar-estado.md)
- [Cargar el secreto de la VPN](docs/runbooks/cargar-secreto-vpn.md)
- [Conmutación a DR](docs/runbooks/conmutacion-dr.md)
- [Rotar la llave de firma](docs/runbooks/rotar-llave-firma.md) (sin ensayar de punta a punta)

**Evidencias**

- [Simulacro de DR, 22 nov](docs/runbooks/simulacro-dr-2026-11-22.md)
- [Prueba de Binary Authorization, 22 nov](docs/runbooks/prueba-binary-authorization-2026-11-22.md)
- [Prueba de GitOps en prod, 23 nov](docs/runbooks/prueba-gitops-prod-2026-11-23.md)
- Mediciones del pipeline: [22 nov](docs/runbooks/medicion-pipeline-2026-11-22.md), [23 nov](docs/runbooks/medicion-pipeline-2026-11-23.md) y [completa](docs/runbooks/medicion-completa-2026-11-23.md)
- [Inventario de activos, 23 nov](docs/runbooks/inventario-activos-2026-11-23.md)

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
