# Diagramas de lo construido

Cuatro diagramas de lo que **existe en el código de `main`** y de lo que se
desplegó en el proyecto sandbox. No son el diseño original de las Fases 1 y 2:
donde el código se aparta de ese diseño, se sigue el código y se cita el ADR.
GitHub dibuja los bloques Mermaid directamente.

Corte: 26 de noviembre de 2026, sobre `origin/main` (merge del PR #133).

## Cómo leerlos

| Marca en el diagrama | Significado |
|---|---|
| Caja con borde continuo | Existe en el código **y** está desplegada hoy en el sandbox |
| Caja con borde punteado y la palabra **apagado** | Existe en el código, pero su interruptor está apagado por defecto. Se enciende con un PR o una variable del repo |
| Caja con borde punteado y las palabras **bajo demanda** | Se levanta para medir o para un simulacro y se destruye después |
| Caja con borde punteado y las palabras **solo código** | Nunca se aplicó en GCP. Tiene pruebas con proveedor simulado (`mock_provider`) |

El estilo punteado puede perderse en algunos visores; por eso cada caja lo dice
también con palabras.

## 1. Arquitectura general

Hay **un solo proyecto de GCP, sin organización** ([ADR 0004](adr/0004-modo-sandbox.md),
[ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md)). Todas las etapas
comparten ese proyecto. Cada etapa tiene su propio estado en el bucket de
`0-bootstrap` y lee las salidas de las anteriores con `terraform_remote_state`.

```mermaid
flowchart TB
  subgraph gh["GitHub · repositorio privado, plan gratuito (ADR 0007)"]
    wf["Workflows CI, Apply, Drift, Build, Infracost"]
  end

  subgraph sandbox["Proyecto sandbox de GCP · sin organización (ADR 0004 y 0021)"]
    direction TB
    s0["0-bootstrap · aplicado en local, permanente (ADR 0006)<br/>bucket de estado con CMEK · cuentas plan, apply, build y deploy sin llaves<br/>Workload Identity Federation limitada al repo<br/>apply, build y deploy solo desde main y por apply_actors · plan también desde PR"]
    s2["2-security · desplegado<br/>Cloud KMS: llaves por entorno y región, rotación 90 días<br/>Secret Manager · Binary Authorization · Artifact Registry"]
    s6["6-observability · desplegado (ADR 0010)<br/>bucket de logs con CMEK · sink · alertas de auditoría · tablero"]
    s3["3-networks<br/>shared y dev desplegados · qa y prod bajo demanda"]
    s5["5-workloads<br/>dev desplegado · prod bajo demanda · qa solo código"]
  end

  subgraph sinorg["Solo código · necesitan organización (ADR 0021)"]
    s1["1-org · solo código<br/>carpetas, grupos, políticas de organización, sink de organización"]
    s4["4-projects · solo código<br/>un proyecto por entorno · VPC Service Controls para prod en dry-run"]
  end

  wf -->|"tokens de corta vida por WIF"| s0
  s0 -->|"estado y cuentas"| s2
  s2 -->|"llaves"| s6
  s2 -->|"llaves"| s3
  s3 -->|"subredes, PSA"| s5
  s2 -->|"llaves, attestor, repositorios"| s5
  s1 -.->|"orden previsto, nunca aplicado"| s4
  s4 -.->|"proyectos por entorno"| s3

  classDef off stroke-dasharray: 5 5
  class s1,s4 off
  style sinorg stroke-dasharray: 5 5
```

Estado por entorno (hoy, 26 nov 2026):

| Entorno | Red (`3-networks`) | Cómputo y datos (`5-workloads`) | En `TF_ROOTS` |
|---|---|---|---|
| shared (hub) | Desplegada | — | Sí |
| dev | Desplegada | Desplegado. El clúster GKE se destruyó el 25 nov para liberar cuota de SSD y lo recreó el Apply del merge del PR #131 (corrida 45746566948, 26 nov 03:04 UTC, "2 added"). Cloud SQL de dev, intacto. LLM, Redis, Cloud Run y balanceador interno **apagados** | Sí |
| qa | **Bajo demanda**: se levantó el 23 y el 24 nov y se destruyó | **Solo código** (`stages/5-workloads/envs/qa`, nunca aplicado) | No |
| prod | **Bajo demanda**: destruida; quedan 3 restos de Private Service Access | **Bajo demanda**: levantado por el pipeline el 25 nov y destruido el 26 nov | No |

`TF_ROOTS` hoy: `security`, `observability`, `shared`, `dev`, `workloads-dev`.

## 2. Red

Hub-and-spoke con **VPC Network Peering** ([ADR 0001](adr/0001-peering-vs-ncc.md)),
no una sola Shared VPC. **Cloud NAT en cada spoke y en cada región**
([ADR 0002](adr/0002-nat-por-spoke.md)), no en el hub. Rangos tomados de
`stages/3-networks/envs/*/variables.tf`: cada entorno reserva un /16 y su subred
principal es un /20 dentro de él.

```mermaid
flowchart TB
  internet(("Internet"))

  oficina["Oficina simulada bnt-sim-onprem-vpc · 192.168.0.0/16<br/>apagado: enable_onprem_simulation = false<br/>(la oficina real de Banorte no está conectada)"]

  subgraph hub["Hub bnt-common-net-hub-vpc · 10.0.0.0/16 · desplegado"]
    direction TB
    hubsn["Subredes 10.0.0.0/24 us-central1 · 10.0.1.0/24 us-east4"]
    cr["Cloud Router ASN 64514<br/>existe, sin sesiones BGP"]
    vpn["HA VPN · 2 túneles · BGP<br/>apagado: vpn_mode = none"]
    dnsin["DNS: política inbound"]
    dnsfwd["DNS: zona de reenvío a la oficina<br/>apagado: onprem_dns_domain = null"]
    fwhub["Firewall deny-all"]
  end

  subgraph dev["Spoke dev · 10.10.0.0/16 · desplegado"]
    direction TB
    devsn["Subred 10.10.0.0/20 us-central1<br/>pods 10.10.64.0/18 · servicios 10.10.128.0/20<br/>proxy-only 10.10.32.0/23"]
    devnat["Cloud Router + Cloud NAT us-central1"]
    devpsa["PSA 10.10.240.0/20 → Cloud SQL de dev"]
    devfw["Firewall: deny-other-envs · allow IAP · deny-all"]
  end

  subgraph qa["Spoke qa · 10.20.0.0/16 · bajo demanda"]
    direction TB
    qasn["Subred 10.20.0.0/20 us-central1<br/>pods 10.20.64.0/18 · servicios 10.20.128.0/20<br/>proxy-only 10.20.32.0/23"]
    qanat["Cloud Router + Cloud NAT us-central1"]
    qapsa["PSA 10.20.240.0/20"]
    qafw["Firewall: deny-other-envs · allow IAP · deny-all"]
  end

  subgraph prod["Spoke prod · 10.30.0.0/16 · bajo demanda"]
    direction TB
    prodsn["Subred 10.30.0.0/20 us-central1<br/>pods 10.30.64.0/18 · servicios 10.30.128.0/20<br/>proxy-only 10.30.32.0/23"]
    prodsn4["Subred DR 10.30.16.0/20 us-east4<br/>pods 10.30.160.0/19 · servicios 10.30.144.0/20<br/>proxy-only 10.30.34.0/23"]
    prodnat["Cloud NAT ×2 · una por región"]
    prodpsa["PSA 10.30.240.0/20 → Cloud SQL de prod"]
    prodfw["Firewall: deny-other-envs · allow IAP · deny-all"]
  end

  oficina <-->|"IPsec + BGP · 169.254.0.0/30 y 169.254.1.0/30 · apagado"| vpn
  vpn --- cr
  hub <-->|"peering · hub exporta rutas custom"| dev
  hub <-->|"peering"| qa
  hub <-->|"peering"| prod
  devnat -->|"solo salida"| internet
  qanat -->|"solo salida"| internet
  prodnat -->|"solo salida"| internet

  dev -.-|"sin ruta: peering no transitivo + deny-other-envs"| qa
  qa -.-|"sin ruta"| prod

  classDef off stroke-dasharray: 5 5
  class oficina,vpn,dnsfwd off
  style qa stroke-dasharray: 5 5
  style prod stroke-dasharray: 5 5
```

Notas:

- **Firewall** (`modules/firewall`): una política de red por VPC. `deny-other-envs`
  (prioridad 500) niega el ingreso desde los /16 de los otros dos entornos y se
  evalúa antes que cualquier `allow`. `allow-iap-admin` abre tcp 22 y 3389 solo
  desde `35.235.240.0/20`. También hay `allow-health-checks` y `allow-internal`.
  `deny-all-ingress` es la última regla.
- **`allow-onprem` no se crea:** el módulo omite una regla sin puertos y
  `onprem_allowed_ports` está vacío por defecto.
- **La oficina no llegaría a Cloud SQL por IP privada** aunque la VPN estuviera
  encendida: son dos saltos de peering (ADR 0001, "Limitación conocida").
- **Hub sin NAT:** el Cloud Router del hub es solo para la VPN.
- Detalle de recursos por caja: [red/diagrama-red.md](red/diagrama-red.md). Ese
  documento es del 9 nov y dibuja la VPN y el reenvío DNS como si estuvieran
  encendidos.

## 3. Prod en dos regiones

Prod **no está encendido de forma permanente** ([ADR 0009](adr/0009-computo-y-datos.md)).
Se levantó completo por el pipeline el 25 nov 2026 y se destruyó el 26 nov
([levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md)).
En el código, el clúster de DR, GitOps y Backup and DR están **apagados por defecto**.

```mermaid
flowchart LR
  subgraph usc1["us-central1 · principal"]
    direction TB
    gke["GKE Autopilot privado bnt-prod-app-gke<br/>sin IP pública · Workload Identity<br/>protección contra borrado"]
    cs["Config Sync con prevent_drift<br/>apagado: gitops_package_digest = null"]
    sql["Cloud SQL PostgreSQL 18 · REGIONAL (HA)<br/>solo IP privada · CMEK · login IAM · PITR"]
    bkp["Backup and DR · bóveda, 30 días<br/>apagado: backup_dr_enabled = false"]
    gcs["Bucket de datos con CMEK"]
    kmsc["KMS prod-usc1"]
  end

  subgraph comun["Compartido · 2-security, us-central1"]
    direction TB
    img["Artifact Registry bnt-common-images<br/>imágenes firmadas"]
    cfg["Artifact Registry bnt-common-config<br/>paquetes OCI de manifiestos"]
    ba["Binary Authorization del proyecto<br/>prod bloquea lo no firmado · solo dev en DRYRUN"]
  end

  subgraph use4["us-east4 · DR"]
    direction TB
    gkedr["GKE Autopilot de DR bnt-prod-app-gke-dr<br/>apagado: dr_cluster_enabled = false"]
    rep["Réplica de Cloud SQL · ZONAL<br/>se promueve a mano (runbook conmutacion-dr)"]
    kmse["KMS prod-use4"]
  end

  sql -->|"replicación asíncrona entre regiones"| rep
  sql -.->|"respaldo diario · apagado"| bkp
  cs -->|"jala el paquete por digest"| cfg
  cs -->|"aplica manifiestos"| gke
  gke -->|"imagen por digest"| img
  gkedr -.->|"imágenes desde us-central1"| img
  ba -->|"admite solo con firma del attestor"| gke
  ba -.->|"misma política"| gkedr
  kmsc --- sql
  kmse --- rep
  kmse --- gkedr

  classDef off stroke-dasharray: 5 5
  class cs,bkp,gkedr off
```

Notas:

- **Config Sync solo apunta al clúster principal.** `gitops.tf` conecta
  `module.gke`; `dr.tf` no conecta GitOps al clúster de DR.
- **Promover a prod** = un PR que cambia `gitops_package_digest` y pasa por las
  aprobaciones del Apply ([ADR 0014](adr/0014-gitops-para-prod.md)). Se hizo
  por el pipeline el 25 nov (PR #125) y el cambio de digest (PR #129) tardó
  37 s en llegar al pod.
- **La DR depende de us-central1:** Artifact Registry y el keyring
  `common-usc1` viven solo ahí. Si esa región cae, el clúster de DR no podría
  jalar imágenes. La réplica promovida queda `ZONAL`, sin alta disponibilidad.
- **Backup and DR nunca se encendió** ([ADR 0023](adr/0023-backup-and-dr-para-cloud-sql.md)).
  Hoy la base usa los respaldos nativos de Cloud SQL (diarios, PITR).
- Ningún punto de entrada para clientes: no hay balanceador global, Cloud Armor
  ni dominio (ver la tabla del final).

## 4. Pipeline

### 4.1 Infraestructura: PR, CI, Apply y Drift

`0-bootstrap` no está en ningún workflow: se aplica en local. El Apply no hace
nada sin `PIPELINE_ENABLED = true` y solo corre las raíces que estén en
`TF_ROOTS`; con el valor de hoy, los jobs de qa y prod se saltan.

```mermaid
flowchart TB
  pr["Pull request a main"]

  subgraph ci["ci.yml · en cada PR"]
    direction TB
    ver["verificar: fmt · validate · terraform test · tflint · checkov"]
    plan["plan de cada raíz con la cuenta de solo lectura<br/>publicado como comentario en el PR"]
    ver --> plan
  end

  ic["infracost.yml · en cada PR<br/>diferencia de costo mensual comentada<br/>se salta sin INFRACOST_API_KEY"]

  pr --> ci
  pr --> ic
  ci --> merge["Merge a main · nadie lo exige: sin protección de rama"]

  subgraph apply["apply.yml · push a main · PIPELINE_ENABLED y TF_ROOTS"]
    direction TB
    sec["security"]
    obs["observability"]
    sh["shared"]
    dv["dev"]
    wdv["workloads-dev"]
    q["qa · bajo demanda"]
    wq["workloads-qa · solo código"]
    pp["prod-plan · red de prod"]
    pa["prod-approval · issue, 2 aprobaciones, 6 h"]
    pap["prod-apply"]
    wpp["workloads-prod-plan"]
    wpa["workloads-prod-approval · issue, 2 aprobaciones, 6 h"]
    wpap["workloads-prod-apply"]
    sec --> obs
    sec --> sh --> dv --> wdv --> q --> wq --> pp
    pp -->|"hay cambios"| pa --> pap --> wpp
    pp -->|"sin cambios: no pide aprobación"| wpp
    wpp -->|"hay cambios"| wpa --> wpap
  end

  merge --> apply
  merge --> pd["push-directo.yml<br/>abre un issue si el commit no vino de un PR"]

  dr["drift.yml · diario 13:00 UTC<br/>plan -detailed-exitcode · solo lectura"]
  dr -->|"si hay drift"| issue["Issue en el repositorio"]

  classDef off stroke-dasharray: 5 5
  class q,wq,pp,pa,pap,wpp,wpa,wpap off
```

Notas:

- **Aprobación de prod** con la acción `trstringer/manual-approval`: abre un
  issue y espera 2 comentarios `approve` de `PROD_APPROVERS`; quien lanzó la
  corrida no cuenta. Si nadie aprueba en 6 h, la corrida se cancela. Cada
  etapa aplica exactamente el plan que vieron los aprobadores
  ([ADR 0007](adr/0007-pipeline-sin-github-pro.md)).
- **Las mediciones usaron 1 aprobación autoaprobada** (`PROD_MIN_APPROVALS=1`,
  `PROD_ALLOW_SELF_APPROVAL=true`). El flujo con 4 aprobaciones de personas
  distintas a quien lanza no se ha probado.
- **Las cuentas de apply, build y deploy solo aceptan tokens de `main`**
  disparados por los usuarios de `apply_actors` (`stages/0-bootstrap/wif.tf`).
  La de plan, que solo lee, la puede usar cualquier workflow del repositorio,
  incluidos los pull requests y el drift.
- `0-bootstrap`, `1-org` y `4-projects` no están en el Apply.

### 4.2 Aplicación: Build

```mermaid
flowchart TB
  push["Push a main en app/ o a mano"]

  subgraph build["build.yml · job build · cuenta bnt-common-build"]
    direction TB
    b1["docker build y push a bnt-common-images"]
    b2["Trivy sobre el digest<br/>falla con CRÍTICAS que tienen arreglo"]
    b3["Firma el digest del índice y el de la plataforma<br/>attestation de Binary Authorization con llave de KMS"]
    b4["Comprueba la firma · hasta 6 intentos"]
    b1 --> b2 --> b3 --> b4
  end

  dd["deploy-dev · cuenta bnt-common-deploy<br/>kubectl por el endpoint DNS de GKE con IAM<br/>despliega por digest en dev"]
  pk["publicar-paquete<br/>oras sube los manifiestos con el digest firmado<br/>a bnt-common-config · no toca ningún clúster"]

  push --> build
  b4 --> dd
  b4 --> pk
  pk -->|"un PR pone el digest en gitops_package_digest"| prodapply["Apply de prod con aprobaciones · Config Sync lo jala"]

  classDef off stroke-dasharray: 5 5
  class prodapply off
```

Notas:

- Si Trivy falla, la imagen queda subida **sin firma**, y Binary Authorization
  no la admite en ningún clúster.
- Solo dev tiene abierto el endpoint DNS del plano de control
  ([ADR 0013](adr/0013-despliegue-por-endpoint-dns.md)). qa y prod no se
  despliegan desde el Build.

## Lo que no se dibujó y por qué

| Parte | Por qué no está en los diagramas |
|---|---|
| Balanceador global, Cloud Armor y certificado TLS (flujo 1 de entrada de clientes) | El módulo `cloud-armor` existe, pero ninguna raíz lo llama: falta un dominio de Banorte ([ADR 0009](adr/0009-computo-y-datos.md), [ADR 0018](adr/0018-alcance-de-la-fase-3.md)) |
| Memorystore, Cloud Run y balanceador interno de dev | Están en `stages/5-workloads/envs/dev` (`redis.tf`, `run.tf`, `ilb.tf`), **apagados por defecto**. Se encendieron, se probaron y se apagaron el 23 y 24 nov ([ADR 0017](adr/0017-contrasena-de-redis-en-el-estado.md), [ADR 0018](adr/0018-alcance-de-la-fase-3.md)). Solo existen en dev |
| Servidor LLM de dev (`bnt-dev-app-llm`) | Extra fuera del alcance, **apagado** (`llm_server_enabled = false`) ([ADR 0015](adr/0015-servidor-llm.md)) |
| Filestore | Solo módulo, ninguna raíz lo llama ([ADR 0019](adr/0019-filestore-sin-desplegar.md)) |
| MIG | No se construye ([ADR 0020](adr/0020-mig-no-se-construye.md)) |
| VPC Service Controls | Está en `4-projects` (solo código, dry-run) y necesita organización. Se nombra en el diagrama 1 y no se dibuja el perímetro ([ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md)) |
| Grupos `gcp-*` y políticas de organización | Viven en `1-org`, solo código. En el sandbox los permisos van a cuentas de servicio ([ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md)) |
| Flujo de DNS paso a paso | Ya está en [red/diagrama-red.md](red/diagrama-red.md). Depende de la zona de reenvío, que hoy está apagada |
| Llaves de KMS una por una, cuentas de servicio y permisos | Demasiado detalle para un diagrama; están en `stages/2-security` y `stages/0-bootstrap` ([ADR 0006](adr/0006-bootstrap-permanente-y-wif.md), [ADR 0008](adr/0008-llaves-y-secretos.md)) |
| Contenido de `6-observability` (métricas, alertas, tablero) | Es una sola caja en el diagrama 1 ([ADR 0010](adr/0010-observabilidad.md)) |
| Workflow `drill-images.yml` | Solo se lanza a mano para copiar y firmar las imágenes del simulacro de DR; no forma parte del flujo normal |
| Acceso de emergencia a prod (break-glass) | Es un procedimiento, no infraestructura ([ADR 0024](adr/0024-acceso-de-emergencia-a-prod.md)) |
| Los 3 restos de la red de prod (VPC vacía, rango y conexión de PSA) | Son residuos que Google no libera, no parte del diseño ([medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md)) |
| Oficinas reales de Banorte | No están conectadas: falta la ventana para probar la HA VPN (pendiente 5 de `CLAUDE.md`). Se dibuja solo la oficina simulada, apagada |
