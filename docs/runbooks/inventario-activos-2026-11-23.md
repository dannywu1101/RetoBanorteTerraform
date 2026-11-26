# Evidencia — inventario de activos contra el estado de Terraform (23 de noviembre de 2026)

Objetivo 2 de CLAUDE.md: **cero recursos creados manualmente**, verificado con Cloud Asset Inventory.

Se hizo a nivel de proyecto, que no necesita organización. Es el sandbox, no producción: prod no estaba desplegado.

**Resultado: lo único que existe sin administrar y que no creó Google como consecuencia de algo administrado es la red `default` (con sus subredes, rutas y 4 reglas de firewall), la cuenta de servicio por defecto de Compute Engine y un permiso `owner` dado a una persona.** No hay ninguna llave de cuenta de servicio creada por usuarios.

Hay partes que no se pudieron comparar; están al final.

## Cómo se hizo

1. Se habilitó la API `cloudasset.googleapis.com` por Terraform (`2-security`, PR #42).
2. Se listó todo lo que existe: `gcloud asset search-all-resources --scope=projects/<proyecto>`.
3. Se bajó el estado de Terraform de las 6 raíces (`0-bootstrap`, `2-security`, `3-networks/shared`, `3-networks/dev`, `5-workloads/dev`, `6-observability`) y de `3-networks/prod`, que conserva 3 restos.
4. Cada activo se buscó en el estado por su identificador y, donde los servicios nombran distinto, por su nombre visible.
5. Lo que no apareció se revisó a mano y con consultas en vivo.

Totales: **1228 activos** en el inventario y **213 recursos** en el estado.

## Resultado por grupo

| Grupo | Activos | Qué es |
|---|---|---|
| Administrado por Terraform | 96 | Coincide con un recurso del estado |
| Dentro del clúster (Kubernetes) | 679 | Objetos del clúster de dev: los crean GKE y el workflow Build, no Terraform |
| Creado por Google o por el pipeline a partir de algo administrado | 362 | Ver la tabla siguiente |
| **Sin administrar** | **91** | Red `default` y cuenta por defecto de Compute Engine |

### Creado a partir de algo administrado (362)

| Activos | Qué son |
|---|---|
| 165 | DNS interno del clúster: zonas, políticas y registros `cluster.local` que crea GKE |
| 54 | Imágenes y paquetes en Artifact Registry, publicados por el workflow Build |
| 32 | APIs habilitadas que no están en Terraform (ver nota) |
| 22 | Versiones de las llaves de KMS administradas |
| 17 | Rutas automáticas de las VPC administradas |
| 14 | Respaldos de Cloud SQL |
| 10 | Grupos de nodos de Autopilot |
| 9 | Ajustes por zona de Compute Engine |
| 8 | Catálogo interno de Google (`@bigquery`, `@storage`, ...) |
| 6 | Registros dentro de las zonas DNS propias (SOA, NS y los administrados) |
| 6 | Fleet por defecto y funciones de fleet que Google activa sola |
| 4 | Temas de Pub/Sub de Container Analysis |
| 3 | Direcciones que crean Cloud NAT y Cloud DNS |
| 3 | Service Directory del clúster (Private Service Connect) |
| 6 | Sinks, buckets de logs y almacén de trazas por defecto (`_Default`, `_Required`, `_Trace`) |
| 2 | Reglas de firewall `gke-*` que crea GKE |
| 1 | Facturación del proyecto |

**Nota sobre las 32 APIs.** Terraform habilita 19. Las otras 32 están encendidas sin estar en el código: `bigquery` y sus variantes, `logging`, `monitoring`, `pubsub`, `oslogin`, `cloudtrace`, `datastore`, `file`, `backupdr`, `gkebackup`, entre otras. Casi todas las enciende Google por defecto en un proyecto nuevo o al habilitar otra API que depende de ellas. **Con esta herramienta no se puede saber cuál encendió una persona**; para eso hacen falta los logs de auditoría.

## Sin administrar (91)

| Recurso | Cantidad | Origen | Qué hacer |
|---|---|---|---|
| Red `default` | 1 | La crea Google en todo proyecto nuevo | Borrarla (ADR 0016, pendiente de aprobación) |
| Subredes de `default` | 42 | Una por región | Se van con la red |
| Rutas de `default` | 43 | Automáticas | Se van con la red |
| Reglas `default-allow-ssh`, `-rdp`, `-icmp`, `-internal` | 4 | Las crea Google con la red | Borrarlas con la red; SSH y RDP están abiertos a internet |
| Cuenta de servicio por defecto de Compute Engine | 1 | La crea Google al habilitar Compute | Nada la usa y no tiene llaves. Deshabilitarla es una mejora pendiente |

Nada de esto lo creó una persona, pero tampoco está en Terraform: cuenta como excepción documentada, no como "cero".

## Permisos del proyecto

Asset Inventory no lista los permisos como recursos, así que se compararon aparte con `gcloud projects get-iam-policy`.

| Permisos a nivel de proyecto | Cantidad |
|---|---|
| Vivos | 65 |
| En el estado de Terraform | 49 |
| Coinciden | 49 de 49 |
| Vivos y no en el estado | 16 |

Los 16 que no están en el estado:

- **15 son de agentes de servicio de Google** (`compute.serviceAgent`, `container.serviceAgent`, etc.). Google los da solo al habilitar cada API.
- **1 es el rol `owner` de una persona.** Es quien creó el proyecto y aplicó `0-bootstrap`. Contradice "los permisos se dan a grupos, nunca a personas" (CLAUDE.md 3.2). En el sandbox no hay grupos porque no hay organización; queda como excepción.

**Llaves de cuentas de servicio creadas por usuarios: 0**, revisadas en todas las cuentas del proyecto (regla 2).

## Entradas viejas del inventario

El inventario traía activos que ya no existen. Se comprobó en vivo que no están:

| En el inventario | En vivo |
|---|---|
| 8 grupos de nodos del clúster `bnt-prod-app-gke` | El clúster no existe |
| 4 zonas DNS de encarnaciones anteriores del clúster de dev | Solo existe la zona del clúster actual |
| 2 respaldos de las instancias de Cloud SQL de prod | Solo hay 5 respaldos, todos de dev |

Es retraso del índice de búsqueda de Asset Inventory, no recursos huérfanos. Conviene saberlo: **el inventario puede mostrar durante horas algo que ya se borró.**

## Lo que no se pudo comparar

| Qué | Por qué | Cuántos recursos del estado |
|---|---|---|
| Permisos sobre recursos concretos (llaves, cuentas, buckets, repositorios, notas) | Asset Inventory no los lista como recursos y solo se compararon los del proyecto. Faltaría `search-all-iam-policies` | 46 |
| Reglas dentro de las políticas de firewall y sus asociaciones | El inventario lista la política, no cada regla | 11 |
| Peerings entre redes, Cloud NAT, base y usuario de Cloud SQL, identidades de agentes, configuración de auditoría | No aparecen como activos propios en la búsqueda | 9 |
| Quién habilitó cada API | Hace falta el log de auditoría | — |
| Objetos de Kubernetes | Viven dentro del clúster; no los administra Terraform. Habría que compararlos con los manifiestos del repo | — |
| **Producción** | No estaba desplegada. El objetivo habla de producción | — |
| qa | Nunca se ha desplegado | — |

### Actualización del 24 de noviembre: lo que el script ya compara

Desde el PR `feat/inventario-permisos-firewall-k8s`, `scripts/inventario-activos.sh`
cierra tres filas de la tabla de arriba. Clasifica con las mismas clases
(administrado, de Google, derivado, sin administrar), y `--estricto` cuenta lo
que queda sin administrar en **todas** las categorías, Kubernetes incluido.

| Qué | Cómo se compara | Límite que queda |
|---|---|---|
| Permisos sobre recursos concretos | `gcloud asset search-all-iam-policies`: cada terna (recurso, rol, miembro) contra los `*_iam_member`, `*_iam_binding` y `*_iam_policy` del estado | No compara las condiciones de IAM. Las notas de Container Analysis no están en el índice: sus 2 permisos se informan como "no cubiertos". Los miembros de conveniencia de los buckets (`projectOwner:` y similares) cuentan como de Google |
| Reglas de las políticas de firewall y sus asociaciones | `gcloud compute network-firewall-policies list` (globales y regionales): por política y prioridad; si la prioridad coincide pero cambian `action`, `direction` o `disabled`, cuenta como sin administrar | No compara el resto de campos de la regla (rangos, puertos, destinos). Las 4 reglas por defecto (prioridad 2147483644 o más) cuentan como de Google. No cubre políticas jerárquicas (de organización o carpeta) |
| Objetos de Kubernetes | `kubectl get <tipo> -A -o json --show-managed-fields` de cada clúster con contexto en el kubeconfig; contra los manifiestos de `app/demo/k8s` (también son el paquete de GitOps) por tipo, espacio y nombre | Solo con credenciales (`gcloud container clusters get-credentials ... --dns-endpoint`); sin ellas el clúster sale "no comparado". El origen "sistema" se decide por el espacio, el primer gestor de `managedFields` y, a falta de él, etiquetas y prefijos: es una heurística. Sin eventos ni métricas. Solo se guardan `kind`, `apiVersion` y `metadata`, sin anotaciones |

Además se lee el estado de `workloads-qa` (`stages/5-workloads/envs/qa`) si la carpeta existe.

Sigue sin compararse: peerings, Cloud NAT, base y usuario de Cloud SQL,
identidades de agentes, configuración de auditoría y quién habilitó cada API.
Producción y qa siguen sin desplegarse. La primera corrida contra dev está en
`evidencia-2026-11-24/inventario-activos-dev-ampliado.txt`.

## Qué significa para el objetivo 2

- **Medido en el sandbox:** de lo que se pudo comparar, no hay nada creado a mano por el equipo. Lo no administrado lo creó Google.
- **No medido:** producción, los permisos por recurso y los objetos dentro del clúster.
- **Para dar el objetivo por cumplido** falta repetir esto con prod desplegado, borrar la red `default` y cerrar las partes que no se pudieron comparar.

## Actualización del mismo día

Después de este inventario se borró la red `default` con sus 4 reglas de
firewall (ADR 0016), y el inventario se volvió a correr con
`scripts/inventario-activos.sh`, ya versionado.

| Medición (UTC) | Qué había cambiado | Sin administrar |
|---|---|---|
| Primera, antes de las 18:39 | Nada | 91 |
| 18:57 | Red `default` borrada | 1: la cuenta por defecto de Compute Engine |
| Tras las 19:48 | Esa cuenta deshabilitada por Terraform (PR #47) | **0** |

En la última medición: 1144 activos; 97 administrados, 680 objetos de
Kubernetes, 359 creados por Google o el pipeline a partir de algo
administrado, y 8 entradas viejas del índice (grupos de nodos del clúster de
prod, que ya no existe). Permisos de proyecto: 49 de 49 coinciden; fuera del
estado siguen 15 de agentes de Google y el rol `owner` de una persona.

"Cero sin administrar" vale para lo que el script compara. Lo de la sección
"Lo que no se pudo comparar" sigue igual, y producción sigue sin medirse.

## Actualización del 26-27 nov: lo de Google va aparte

El inventario con prod del 26 nov (`evidencia-2026-11-26/inventario-activos-con-prod.txt`)
dio 45 "sin administrar" (19 activos y 26 objetos de Kubernetes), y ninguno
estaba hecho a mano. El script ya no los esconde: los clasifica.

- **Nuevo grupo de activos `de_google (administrado por Google)`**, que no
  cuenta en el total "Sin administrar". Entran las llaves de cuenta de servicio
  con `keyType` `SYSTEM_MANAGED`, que se leen con una consulta más
  (`search-all-resources --asset-types=iam.googleapis.com/ServiceAccountKey --read-mask=name,assetType,versionedResources`).
  También entran las funciones de fleet `authorizer`, `fleetobservability` y
  `metering` de una membresía que está en el estado. Una llave `USER_MANAGED`,
  o una cuyo tipo no se pudo leer, sigue contando como sin administrar
  (regla 2: ninguna llave de cuenta de servicio).
- **Arreglos de coincidencia:** las 8 métricas de logs de `6-observability`
  no coincidían porque el estado guarda solo el nombre (`bnt-audit-...`) y el
  índice usa `projects/<proyecto>/metrics/<nombre>`. La función
  `configmanagement` de la membresía viene de `google_gke_hub_feature_membership`,
  cuyo id tampoco es el del índice. Las dos ahora cuentan como administradas.
- **Kubernetes:** los 19 objetos que instala GKE al activar Config Sync (gestor
  `ConfigSync-applyset` o `configsync.gke.io/reconciler-manager`) y los de las
  funciones de fleet y de GKE (`ConfigSync/config-sync`, `metering`, el
  ClusterRoleBinding `configmanagement`, el APIService `v1beta1.metrics.k8s.io`)
  pasan a `de_google`. Las solicitudes de certificado `node-csr-*` del kubelet
  pasan a `derivado`. Se reconocen por **tipo y nombre exactos**, solo si son
  de clúster y no los creó una herramienta de usuario (kubectl, helm...). Un
  objeto nuevo de Config Sync sale como sin administrar hasta que se agregue a
  la lista. Un objeto del paquete de GitOps que no está en el repo sigue sin
  administrar.
- La entrada vieja del índice (grupo de nodos de un clúster borrado) ya iba en
  `indice_viejo` y no era parte de los 45.
- Al final, además de "Sin administrar", se imprime una línea "Administrado
  por Google" con la cuenta de cada categoría.

Estas reglas salen de la evidencia del 26 nov y de las pruebas de
`scripts/test_inventario_activos.py`. Con prod arriba no se han vuelto a
medir.

## Cómo repetirlo

```bash
gcloud asset search-all-resources --scope=projects/<proyecto> --format=json > activos.json
terraform -chdir=<raíz> state pull > <raíz>.json   # una vez por raíz
gcloud projects get-iam-policy <proyecto> --format=json > iam.json
```

La primera comparación se hizo con un script de una sola vez. Desde el PR #46 está versionado: `./scripts/inventario-activos.sh` hace los tres pasos de arriba y la comparación, sin imprimir el ID del proyecto.
