# Análisis — `terraform destroy` en dev sin dejar huérfanos

> **NO EJECUTADO: análisis y procedimiento; deuda documentada.** Nadie ha
> corrido `terraform destroy` sobre las dos raíces de dev completas. Este
> documento dice qué se ha destruido ya (con evidencia), qué quedaría huérfano
> y por qué, y el procedimiento exacto para el dueño del proyecto si decide
> hacerlo. Las cifras marcadas **MEDIDO** salen de los runbooks enlazados; las
> marcadas **ESTIMADO** no tienen corrida que las respalde.

Criterio de aceptación del PDF del reto: *"terraform destroy en dev elimina
todos los recursos sin dejar huérfanos"*. En `docs/ENTREGA.md` está como
**No cumplido** (no medido en dev).

- **Quién decide:** el dueño del proyecto. Destruir dev apaga el clúster, la
  base y el bucket que usan la demo y el workflow Build.
- **Quién ejecuta:** una persona con credenciales de apply en local. **No hay
  workflow de destroy** (`grep -i destroy .github/workflows/*.yml` no
  encuentra nada), así que es una excepción a "nada a mano", solo en dev, que
  hay que registrar como las de prod (`levantamiento-prod-2026-11-25.md`,
  sección 7).

Horas en UTC. El ID y el número del proyecto se escriben `<proyecto>` y
`<número>`.

## 1. Qué es "dev"

| Raíz | Prefijo de estado | Qué crea | Llamada en `TF_ROOTS` |
|---|---|---|---|
| `stages/3-networks/envs/dev` | `3-networks/dev` | VPC `bnt-dev-net-spoke-vpc`, subredes, router y Cloud NAT, política de DNS con logs, rango y conexión de Private Service Access (PSA), peering en los dos sentidos con el hub, política de firewall de red (deny-all y reglas mínimas), zonas privadas `dev.gcp.bnt.internal.` y `googleapis.com.` | `dev` |
| `stages/5-workloads/envs/dev` | `5-workloads/dev` | Clúster GKE Autopilot `bnt-dev-app-gke` y la cuenta de sus nodos, Cloud SQL `bnt-dev-app-sql` (base `app` y usuario IAM), bucket `bnt-dev-app-data-<número>`, cuenta `bnt-dev-app` con sus permisos y Workload Identity. Apagados por defecto: LLM (`llm.tf`), Redis (`redis.tf`), Cloud Run (`run.tf`) y balanceador interno (`ilb.tf`) | `workloads-dev` |

Lo que dev **usa pero no es suyo** (no se toca en este procedimiento):

| Raíz | Qué le da a dev | Qué pasa al destruir dev |
|---|---|---|
| `0-bootstrap` | Bucket de estado, cuentas de plan y apply, APIs (`disable_on_destroy = false`, `stages/0-bootstrap/apis.tf:28`) | Nada. Permanente (ADR 0006) |
| `2-security` | Keyring `bnt-dev-sec-usc1-kr` y sus llaves (`stages/2-security/main.tf:56`), agentes de servicio (`agents.tf`), regla de Binary Authorization para `us-central1.bnt-dev-app-gke` en `DRYRUN` (`binauthz.tf:10`), repositorio de imágenes | Nada se borra. Las llaves de KMS **no se pueden borrar** en GCP (ADR 0006); la regla de Binary Authorization queda apuntando a un clúster que no existe, sin efecto y sin drift |
| `3-networks/envs/shared` | VPC del hub, rangos de los entornos, zona de reenvío y política entrante de DNS (las direcciones `dns-forwarding-*` son del hub) | El peering `hub_to_spoke` **está en el estado de dev** (`modules/network-spoke/main.tf:166`), así que se borra con dev. `shared` no cambia |
| `6-observability` | Bucket de logs `bnt-common-logs-<número>` y sink central, alertas, tablero | Los logs de dev ya exportados se quedan hasta su retención (30 días). Es lo esperado, no un huérfano |

Quién lee el estado de dev: solo `stages/5-workloads/envs/dev/main.tf:35`
(`prefix = "3-networks/${local.env}"`) y `stages/4-projects/main.tf:77`, que
no está desplegada. Por eso el orden es **primero `5-workloads/dev` y después
`3-networks/dev`**.

### Lo que existe hoy en dev (consulta de solo lectura, 26 nov ~07:30)

| Recurso | Valor |
|---|---|
| `TF_ROOTS` | `["security","observability","shared","dev","workloads-dev"]` |
| Clúster | `bnt-dev-app-gke`, `RUNNING`, creado el 26 nov 03:06:14 (durante el Apply 45746566948, merge del #131) |
| Cloud SQL | `bnt-dev-app-sql`, `RUNNABLE`, creado el 19 nov 17:39 y **nunca destruido** |
| PSA | Rango `bnt-dev-net-spoke-psa-range` (10.10.240.0/20) y conexión `servicenetworking-googleapis-com` sobre `bnt-dev-net-spoke-vpc` |
| Creado por GKE, fuera de Terraform | Reglas de firewall `gke-bnt-dev-app-gke-12646d3d-all` y `-vms`; zona de Cloud DNS `gke-bnt-dev-app-gke-12646d3d-dns` (`cluster.local.`) con los registros de los servicios del clúster |
| Balanceadores, NEG, discos, VMs | Ninguno (0 forwarding rules, 0 NEG, 0 discos, 0 instancias) |
| Secretos de dev | Ninguno (solo existe `bnt-common-vpn-psk`, de `2-security`): el LLM y Redis están apagados |
| Fleet | 0 membresías: dev no usa Config Sync |
| Bucket de datos | `bnt-dev-app-data-<número>`, borrado suave de 604 800 s (7 días) |

## 2. Lo que ya se destruyó y se volvió a crear

Ninguna de estas corridas destruyó dev completo: todas dejaron fuera Cloud
SQL de dev y la red de dev.

| Fecha | Qué | Cómo | Tiempo | Evidencia |
|---|---|---|---|---|
| 22 nov | Cómputo de dev, 14 recursos (GKE, bucket, cuenta de la app y permisos) | `terraform destroy` local; recreado por el workflow Apply | Recreado en 5 min 58 s (pipeline completo) | [medicion-pipeline-2026-11-22.md](medicion-pipeline-2026-11-22.md) |
| 23 nov | Cómputo de dev, 18 recursos (con el LLM), con `-target` sobre todo menos `module.sql` | `terraform destroy` local | **MEDIDO** 5 min 30 s; recreado en 8 min 1 s (job `workloads-dev`, corrida 45188539792) | [medicion-pipeline-2026-11-23.md](medicion-pipeline-2026-11-23.md) |
| 23 nov | Cómputo de dev, 14 recursos | `terraform destroy` local con `-target` | **MEDIDO** 5 min 16 s | [medicion-completa-2026-11-23.md](medicion-completa-2026-11-23.md) |
| 23 y 24 nov | Red de qa, 20 recursos (mismo módulo `network-spoke` que dev) | `terraform destroy` local | **MEDIDO** 1 min 41 s y 1 min 36 s. **Falla siempre la primera vez** ("peering operation in progress"); el segundo intento borra los 3 que quedan | [medicion-completa-2026-11-23.md](medicion-completa-2026-11-23.md), [medicion-una-corrida-2026-11-24.md](medicion-una-corrida-2026-11-24.md) |
| 24 nov | Cómputo de dev, 14 recursos | `terraform destroy` local con `-target` | **MEDIDO** 5 min 15 s | [medicion-una-corrida-2026-11-24.md](medicion-una-corrida-2026-11-24.md) |
| 23, 24 y 26 nov | Red de prod | `terraform destroy` local | Quedan **los mismos 3 recursos** (VPC vacía, rango y conexión de PSA): *"Producer services ... are still using this connection"* | [medicion-una-corrida-2026-11-24.md](medicion-una-corrida-2026-11-24.md), [levantamiento-prod-2026-11-25.md](levantamiento-prod-2026-11-25.md), sección 7 |
| 25 nov | Clúster GKE de dev (2 recursos) para liberar cuota de SSD | `terraform destroy` local; `workloads-dev` fuera de `TF_ROOTS` | **MEDIDO** 5 min 5 s. Recreado por el Apply del 26 nov 03:04 (corrida 45746566948) | [levantamiento-prod-2026-11-25.md](levantamiento-prod-2026-11-25.md), sección 2 |
| 26 nov | `bnt-dev-app-sql-restore` (instancia temporal de la prueba de respaldo) | Creada y borrada con `gcloud`, fuera de Terraform | Crear 9 min 20 s | [prueba-restauracion-respaldo-2026-11-26.md](prueba-restauracion-respaldo-2026-11-26.md) |

Los 3 restos de prod siguen visibles hoy (`gcloud compute addresses list
--global` muestra `bnt-prod-net-spoke-psa-range`). Nadie ha reintentado el
destroy desde el último fallo: **no se sabe** si Google ya liberó la conexión.

## 3. Qué quedaría huérfano y por qué

Verificado contra el código (`archivo:línea` sobre `04f80bb`).

| # | Pieza | ¿Queda? | Por qué | Código |
|---|---|---|---|---|
| 1 | **Conexión y rango de PSA** de `bnt-dev-net-spoke-vpc`, y con ellos la VPC | **Sí, horas.** Es lo más probable | Google no libera la conexión de `servicenetworking` hasta horas después de borrar Cloud SQL; mientras tanto el borrado de la conexión falla, y el rango y la VPC no se pueden borrar. Pasó tres veces en prod. El módulo no fija `deletion_policy` en la conexión (usa el borrado normal) | `modules/network-spoke/main.tf:132-152` |
| 2 | **Nombre de la instancia de Cloud SQL** | No es un recurso, pero bloquea | GCP no deja reusar el nombre de una instancia borrada durante unos 7 días. **dev no tiene variable de sufijo**: `module "sql"` no pasa `name_suffix` (`stages/5-workloads/envs/dev/main.tf:106-120`), el nombre queda fijo en `bnt-dev-app-sql` (`modules/cloud-sql/main.tf:6`). prod sí la tiene (`stages/5-workloads/envs/prod/variables.tf:19`, `main.tf:120`, `TF_VAR_sql_name_suffix` en el `env:` de todo `apply.yml`, línea 53). El sufijo `restore` también está usado | ver sección 6 |
| 3 | Protección contra borrado | No, en dev | `deletion_protection` vale `false` por defecto en dev (`stages/5-workloads/envs/dev/variables.tf:17-21`) y se pasa a GKE (`main.tf:75`), Cloud SQL (`main.tf:118`) y Cloud Run (`run.tf:32`). El pipeline no la cambia: `apply.yml` no define `TF_VAR_deletion_protection`. Ojo: el módulo `gke` la tiene en `true` por defecto (`modules/gke/variables.tf:105-109`); dev la sobrescribe. El módulo `cloud-sql` no usa `deletion_protection_enabled` (la protección del lado de la API) | `grep -rn deletion_protection_enabled modules/cloud-sql` sin resultados |
| 4 | Objetos del bucket de datos | No en el proyecto; sí en la factura 7 días | `force_destroy = !var.deletion_protection` (`stages/5-workloads/envs/dev/main.tf:129`), así que con `false` Terraform vacía y borra el bucket. Sin `retention_policy` en dev, nada lo impide (`modules/storage/variables.tf:75-77`). El bucket tiene borrado suave de 7 días: los objetos borrados se cobran ese tiempo. El nombre se pudo volver a crear en las recreaciones del 22 al 24 nov | `modules/storage/main.tf:16` |
| 5 | Llaves de KMS | No aplica | Viven en `2-security` (keyring `bnt-dev-sec-usc1-kr`), no en dev. No se pueden borrar | `stages/2-security/main.tf:56` |
| 6 | Imágenes de Artifact Registry | No aplica | Repositorio `bnt-common-images` de `2-security`: `demo` y `drill/*` se quedan a propósito | — |
| 7 | Logs de dev | No aplica | Van al bucket central de `6-observability`, con retención de 30 días | ADR 0010 |
| 8 | Lo que crea GKE fuera de Terraform: reglas `gke-…-all`/`-vms`, zona `gke-…-dns` de `cluster.local.` | **Se espera que no**, sin comprobar en dev | GKE las borra al borrar el clúster. No hay evidencia escrita de que se haya revisado después del destroy del 25 nov. Se comprueba en el paso 7 | — |
| 9 | Balanceadores, NEG, discos y PV creados por Kubernetes | Hoy no hay ninguno | `demo` es un Service `ClusterIP` (`app/demo/k8s/demo.yaml:97`) y no hay PVC. Si alguien crea un Service `LoadBalancer`, un Ingress o un PVC con disco, GKE puede dejar la regla de reenvío, el NEG o el disco si el clúster se borra antes que el objeto. Por eso el paso 3 los borra antes | — |
| 10 | Config Sync y fleet | No aplica | dev no llama `config-sync` y no hay membresías de fleet | `grep config.sync stages/5-workloads/envs/dev/*.tf` sin resultados |
| 11 | Deployment `demo` y namespace `app` | No | Los crea el workflow Build con `kubectl apply` (`.github/workflows/build.yml:271`), no Terraform; se van con el clúster. El siguiente Build fallará mientras no exista el clúster | — |
| 12 | Versiones de Secret Manager | Hoy no hay | El token del LLM y la contraseña de Redis son recursos de sus módulos (`count`); si estuvieran encendidos al destruir, se borran con ellos | `stages/5-workloads/envs/dev/llm.tf:19`, `redis.tf:25` |
| 13 | Permisos | No | Los de la cuenta `bnt-dev-app` y de la cuenta de los nodos están en el estado de dev y se borran con ellas. Los de los agentes de servicio sobre las llaves son de `2-security` y siguen | `stages/5-workloads/envs/dev/main.tf:87-104`, `modules/gke/main.tf:23-45` |
| 14 | Usuario IAM de la base | No, si la base no tiene objetos suyos | En prod no se pudo borrar por el `GRANT` del simulacro (`levantamiento-prod-2026-11-25.md`, sección 7). La base de dev no tiene datos (`prueba-restauracion-respaldo-2026-11-26.md`) | `modules/cloud-sql/main.tf:230-237` |
| 15 | APIs habilitadas e identidades de servicio | No aplica | Las habilitan `0-bootstrap` y `2-security` con `disable_on_destroy = false`, a propósito | `stages/0-bootstrap/apis.tf:28`, `stages/2-security/apis.tf:27` |
| 16 | Respaldos automáticos de Cloud SQL | **No verificado** | Se espera que se borren con la instancia; el módulo no configura retención de respaldos al borrar. No se ha comprobado | — |

## 4. Antes de decidir

| Pregunta | Respuesta |
|---|---|
| ¿Qué se pierde? | El clúster (y con él `demo`), la base `app` (vacía), el bucket de datos (y sus objetos), y la red de dev. Los respaldos de la base se pierden con la instancia (fila 16) |
| ¿Qué deja de funcionar? | El workflow Build (despliega en dev), `scripts/demo-build.sh`, `scripts/llm-explicar-plan.sh` y la guía de demo en vivo |
| ¿Cuándo se puede recrear igual? | El clúster y el bucket, al momento. **Cloud SQL con el mismo nombre, unos 7 días después.** Antes, solo con un PR que agregue sufijo (sección 6) |
| ¿Hay que tocar variables del repo? | **Sí**: sacar `dev` y `workloads-dev` de `TF_ROOTS` (paso 1). Si se quedan, el siguiente merge a `main` recrea dev, igual que el hallazgo 2 de `levantamiento-prod-2026-11-25.md`, y el Drift diario abre un issue por cada raíz |

## 5. Procedimiento (si el dueño decide hacerlo)

Todo desde la raíz del repositorio, en `main` al día. `<bucket>` es
`bnt-common-tfstate-<número>`. Tiempos **ESTIMADO** salvo que se diga otra
cosa.

### Paso 0. Comprobar que se parte limpio (5 min)

```bash
gh run list --workflow=apply.yml --limit 3          # ningún Apply corriendo
./scripts/inventario-activos.sh --guardar           # foto de antes
gcloud compute addresses list --project <proyecto> --global
gcloud services vpc-peerings list --network=bnt-dev-net-spoke-vpc --project <proyecto>
```

Y "No changes" en las dos raíces:

```bash
terraform -chdir=stages/5-workloads/envs/dev init -backend-config="bucket=<bucket>"
terraform -chdir=stages/5-workloads/envs/dev plan
terraform -chdir=stages/3-networks/envs/dev init -backend-config="bucket=<bucket>"
terraform -chdir=stages/3-networks/envs/dev plan
```

Cada carpeta necesita su `terraform.tfvars` (copia de
`terraform.tfvars.example`, no se versiona) con `state_bucket` y
`cost_center`.

### Paso 1. Sacar dev del pipeline (lo hace el dueño, 1 min)

```bash
gh variable set TF_ROOTS --body '["security","observability","shared"]'
```

Sin esto, cualquier merge a `main` vuelve a crear dev a medio destruir. Es un
cambio de variable del repo: lo decide y lo hace el dueño.

### Paso 2. Confirmar que nada está protegido (2 min)

```bash
terraform -chdir=stages/5-workloads/envs/dev state show module.gke.google_container_cluster.this | grep deletion_protection
terraform -chdir=stages/5-workloads/envs/dev state show module.sql.google_sql_database_instance.primary | grep deletion_protection
```

Las dos deben decir `false` (el valor por defecto en dev). Si alguna dice
`true`, **no** se cambia en local: PR que lo deje en `false`, merge y Apply
(con `workloads-dev` todavía en `TF_ROOTS`), y entonces el paso 1. En prod
esto pidió un apply local (`levantamiento-prod-2026-11-25.md`, sección 7); en
dev no debería hacer falta.

### Paso 3. Vaciar lo que Kubernetes crea fuera de Terraform (5 min)

Entrar al clúster por el endpoint DNS
(`gcloud container clusters get-credentials bnt-dev-app-gke --region us-central1 --dns-endpoint --project <proyecto>`)
y revisar:

```bash
kubectl get svc -A --field-selector spec.type=LoadBalancer
kubectl get ingress,pvc -A
```

Hoy no devuelven nada (sección 1). Si aparece algo, borrarlo y esperar a que
desaparezca su regla de reenvío, NEG o disco
(`gcloud compute forwarding-rules list`, `network-endpoint-groups list`,
`disks list`). Opcional: `kubectl -n app scale deployment demo --replicas=0`.

### Paso 4. Destruir `5-workloads/dev` (ESTIMADO 6 a 8 min)

```bash
terraform -chdir=stages/5-workloads/envs/dev destroy
```

Revisar el plan antes de escribir `yes`: unos 17 recursos con LLM, Redis,
Cloud Run y balanceador apagados (14 de cómputo medidos el 24 nov, más la
instancia, la base y el usuario; ESTIMADO, contar en el plan). Referencias
**MEDIDAS**: el clúster tardó 5 min 5 s (25 nov); la base de prod con HA,
3 min 36 s a 3 min 48 s; la de prod sin réplica, 1 min 21 s. Clúster y base
se borran en paralelo.

Si falla el usuario IAM por objetos en la base: `terraform state rm` de
`module.sql.google_sql_user.iam["app"]` y repetir (se va con la instancia),
como en prod.

### Paso 5. Esperar a que Google suelte la conexión de PSA (horas, desconocido)

```bash
gcloud services vpc-peerings list --network=bnt-dev-net-spoke-vpc --project <proyecto>
```

No hay forma documentada de saber cuándo la suelta. En prod tardó "horas"
(nunca se midió cuántas). Se puede intentar el paso 6 enseguida: borrará todo
menos la VPC, el rango y la conexión, y se repite más tarde.

### Paso 6. Destruir `3-networks/dev` (ESTIMADO 2 min por intento, 2 o más intentos)

```bash
terraform -chdir=stages/3-networks/envs/dev destroy
```

Fallos esperados, por lo visto en qa y prod:

| Error | Qué hacer |
|---|---|
| `peering operation in progress` | Reintentar al minuto. Pasó en todas las destrucciones de qa |
| `Producer services ... are still using this connection` | Es el resto de PSA. Reintentar horas después. No borrar a mano |

`shared` no cambia: el peering del lado del hub está en el estado de dev.

### Paso 7. Buscar huérfanos (10 min)

```bash
gcloud compute networks list --project <proyecto> --filter="name~bnt-dev"
gcloud compute addresses list --project <proyecto> --global --filter="name~bnt-dev"
gcloud services vpc-peerings list --network=bnt-dev-net-spoke-vpc --project <proyecto>
gcloud compute firewall-rules list --project <proyecto> --filter="name~gke-bnt-dev"
gcloud dns managed-zones list --project <proyecto> --filter="name~dev"
gcloud compute routers list --project <proyecto> --filter="name~bnt-dev"
gcloud compute forwarding-rules list --project <proyecto>
gcloud compute network-endpoint-groups list --project <proyecto>
gcloud compute disks list --project <proyecto>
gcloud container clusters list --project <proyecto>
gcloud sql instances list --project <proyecto>
gcloud storage buckets list --project <proyecto> --filter="name~bnt-dev"
gcloud iam service-accounts list --project <proyecto> --filter="email~bnt-dev"
gcloud asset search-all-resources --scope=projects/<proyecto> --query="name:bnt-dev"
./scripts/inventario-activos.sh
terraform -chdir=stages/5-workloads/envs/dev state list   # vacío
terraform -chdir=stages/3-networks/envs/dev state list    # vacío
```

Cloud Asset Inventory tarda horas en reflejar un borrado
(`scripts/inventario-activos.sh`, "Límites conocidos"): una línea con
`bnt-dev` justo después no es por fuerza un huérfano; se confirma con el
`gcloud ... list` del servicio. El criterio queda **cumplido** solo si las dos
listas de estado quedan vacías y ningún comando devuelve recursos de dev.
Registrar el resultado en un runbook de evidencia nuevo, con las horas.

## 6. Recrear dev

### La trampa del nombre de Cloud SQL

Durante unos 7 días, `bnt-dev-app-sql` no se puede volver a crear. Dos
salidas:

| Opción | Qué pide | Costo |
|---|---|---|
| Esperar unos 7 días | Nada | dev sin base esa semana |
| PR que agregue un sufijo propio de dev, **con otro nombre que el de prod** | Una variable nueva, p. ej. `dev_sql_name_suffix`, en `stages/5-workloads/envs/dev/variables.tf`, `name_suffix = var.dev_sql_name_suffix` en `module "sql"` y una prueba en `stages/5-workloads/envs/dev/tests/dev.tftest.hcl`. Su default es el sufijo nuevo (ni vacío ni `restore`) | ESTIMADO 30 min de código y pruebas |

**Trampa: no llamarla `sql_name_suffix`.** Los cuatro workflows ponen
`TF_VAR_sql_name_suffix: ${{ vars.PROD_SQL_NAME_SUFFIX }}` en el `env:` de
**todo el workflow**, no solo del job de prod (`apply.yml:53`, `drift.yml:26`,
`ci.yml:85`, `politicas.yml:47`). Terraform lee `TF_VAR_x` en cualquier raíz
que declare `x`: si dev declarara `sql_name_suffix`, el siguiente
levantamiento de prod con `PROD_SQL_NAME_SUFFIX` definido renombraría la base
de dev, es decir, la **reemplazaría** (y en dev `deletion_protection` es
`false`: se borraría con sus datos).

El sufijo va como default en el código, en el mismo PR que recrea dev: en ese
momento la instancia vieja ya no existe, así que el cambio de nombre no
reemplaza nada. Si se fusionara con la base de dev todavía viva, la
reemplazaría: el PR solo se fusiona después del paso 4.

### Cómo recrear

1. Si hace falta, el PR del sufijo (arriba), fusionado.
2. El dueño devuelve dev al pipeline:
   `gh variable set TF_ROOTS --body '["security","observability","shared","dev","workloads-dev"]'`.
3. Lanzar el Apply a mano: `gh workflow run apply.yml --ref main` (tiene
   `workflow_dispatch`). Recorre las raíces en orden: `dev` crea la red y
   después `workloads-dev` el cómputo y la base.
4. Plan posterior "No changes" en las dos raíces y `scripts/demo-build.sh`
   para volver a desplegar `demo`.

Tiempos de referencia: red de prod (22 recursos) **MEDIDO** 1 min 9 s por el
pipeline; cómputo de dev (18 recursos, sin base) **MEDIDO** 8 min 1 s; crear
una instancia de Cloud SQL **MEDIDO** 9 min 20 s (la de la prueba de
respaldo, con `gcloud`). Total de la recreación **ESTIMADO** 15 a 25 min de
máquina.

### Costo

Destruir dev **ahorra** lo que cuesta tenerlo (no medido; el estimado del
proyecto completo con dev arriba es menor a 0.15 USD/h, `CLAUDE.md` §2).
Recrear cuesta minutos de Actions y nada de licencias. El único costo extra
es el borrado suave del bucket (7 días) y, si se espera la semana del nombre,
no tener dev ese tiempo.

## 7. Lo que no se sabe

- Cuántas horas tarda Google en soltar la conexión de PSA (nunca se midió).
- Si GKE borra siempre sus reglas de firewall y su zona `cluster.local.` (se
  espera que sí; no se revisó después del 25 nov).
- Si los respaldos automáticos de Cloud SQL desaparecen con la instancia.
- Cuántos recursos exactos tiene el estado de cada raíz hoy (contar con
  `terraform state list` en el paso 0).

## 8. Deuda que cerraría el criterio sin depender de la espera

- Hacer que la conexión de PSA sobreviva o espere al borrado: por ejemplo,
  `deletion_policy = "ABANDON"` en `google_service_networking_connection`
  (`modules/network-spoke/main.tf:146`) deja la conexión en GCP y el destroy
  termina, pero entonces **sí** queda un huérfano a propósito. No se ha
  probado; decisión de diseño pendiente.
- Sufijo propio de Cloud SQL en dev y qa, con un nombre de variable que no
  coincida con el `TF_VAR_sql_name_suffix` de los workflows (sección 6).
- Un workflow de destroy para dev, con aprobación, para que no sea un paso en
  local.
