# ADR 0013 — El pipeline despliega en dev por el endpoint DNS de GKE

- **Estado:** aceptada para dev. Para prod, ver el ADR 0014 y la sección
  [Prod](#prod) (interruptor para simulacros, apagado por defecto).
- **Fecha:** 2026-11-22 (sección Prod: 2026-11-24)

## Contexto

El ADR 0012 dejó el pipeline construyendo y firmando imágenes, pero sin
desplegarlas: el plano de control de GKE no acepta conexiones desde internet
(ADR 0009) y los runners de GitHub están en internet.

## Decisión

En **dev**, el workflow Build despliega la imagen recién firmada entrando por
el **endpoint DNS** del clúster.

| Pieza | Detalle |
|---|---|
| `modules/gke` | Variable `dns_endpoint_external_access` (apagada por defecto) → `allow_external_traffic` del endpoint DNS |
| `5-workloads/dev` | `deploy_from_pipeline = true`. prod no lo expone |
| Cuenta `bnt-common-deploy` (0-bootstrap) | Sin llaves; Workload Identity solo desde `main` y para `apply_actors`. Rol `container.developer`: despliega cargas, no administra clústeres ni IAM |
| Job `deploy-dev` | Toma el digest del job de build, aplica `app/demo/k8s/demo.yaml` y comprueba que lo que corre es exactamente la imagen firmada |
| Manifiestos | Sin root, sistema de archivos de solo lectura, sin capacidades, sin token de Kubernetes; servicio solo interno |

Cómo protege el endpoint DNS: quien llega debe presentar un token válido de
Google **y** tener el permiso `container.clusters.connect` en el proyecto. No
hay lista de IP. El endpoint por IP **no cambia**: sigue con cero redes
autorizadas.

Separación de funciones: la cuenta de build sube y firma pero no puede tocar el
clúster; la de despliegue despliega pero no puede subir ni firmar.

## Qué cambia respecto al ADR 0009

El ADR 0009 decía "nadie desde internet puede usar kubectl". Ahora, en dev, el
plano de control **sí es alcanzable** desde internet por su endpoint DNS; lo
que lo protege es la identidad, no la red. Es un cambio de postura consciente,
limitado a dev.

## Alternativas

| Opción | Por qué no (ahora) |
|---|---|
| **GitOps** (un componente dentro del clúster jala los cambios) | Es el modelo más cerrado: nadie entra desde fuera. Más piezas que instalar y mantener; no cabe en lo que queda del proyecto. **Candidata para prod** |
| Ejecutor propio dentro de la VPC | No abre nada a internet, pero hay que mantener y parchar una máquina |
| Abrir el endpoint por IP a los rangos de GitHub | Son miles de rangos compartidos con todos los usuarios de GitHub |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| ~~Modelo de despliegue de prod sin definir~~ | Propuesto en el ADR 0014 (GitOps con Config Sync); falta probarlo y el visto bueno de Banorte |
| En sandbox, `container.developer` es de todo el proyecto | Hay un solo proyecto. Hoy solo alcanza dev, que es el único clúster con el endpoint abierto. En landing zone el permiso se daría por entorno |
| Sin límite por espacio de nombres | La cuenta de despliegue puede tocar cualquier carga del clúster. Limitarla pide RBAC de Kubernetes administrado por Terraform |
| Un pod de demostración queda corriendo en dev | Autopilot lo cobra (0.25 vCPU y 512 Mi). Se apaga con `kubectl -n app scale deployment/demo --replicas=0` o borrando el espacio `app` |
| El perímetro VPC Service Controls podría restringir este acceso | Necesita la organización de Banorte |

## Prod

Agregado el 2026-11-24. Para un simulacro (p. ej. el de DR) alguien necesita
usar `kubectl` contra los clústeres de prod. Hasta ahora la única vía era
`master_authorized_cidrs` con una IP `/32` aplicada en local; se decidió **no**
usar esa vía y abrir, **por el pipeline**, el mismo endpoint DNS protegido con
IAM que usa dev.

| Pieza | Detalle |
|---|---|
| `5-workloads/prod` | Variable `dns_endpoint_external_access` (bool, `false` por defecto) → `dns_endpoint_external_access` del módulo `gke` en el clúster principal (`main.tf`) **y** en el de DR (`dr.tf`, si `dr_cluster_enabled`) |
| Workflows Apply, CI y Drift | `TF_VAR_dns_endpoint_external_access: ${{ vars.PROD_DNS_ENDPOINT \|\| 'false' }}`. Va en los tres, como `PROD_SQL_NAME_SUFFIX` (PR #68), para que el plan del CI y el drift diario vean el mismo valor que el Apply |
| Variable de repo `PROD_DNS_ENDPOINT` | **Opcional.** `true` abre; sin definir o `false`, cerrado. Sin el `\|\| 'false'`, una variable vacía hace fallar el plan (Terraform pide un bool; comprobado en local) |
| `modules/gke` | Nueva salida `control_plane_access` (leída del recurso) para que las pruebas de la raíz comprueben lo que le llega a cada clúster |

Encender: poner `PROD_DNS_ENDPOINT = true` y correr el Apply (prod pide sus
aprobaciones). Apagar: borrar la variable (o ponerla en `false`) y correr el
Apply otra vez. Entre una cosa y otra, el plan del CI y el drift muestran el
valor encendido, no una diferencia.

### Quién puede entrar con el endpoint abierto

El endpoint DNS pide un token de Google **y** el permiso
`container.clusters.connect` en el proyecto. No hay lista de IP.

| Identidad | ¿Entra a prod? | Por qué |
|---|---|---|
| La persona que hace el simulacro, con su propia cuenta de Google | **Sí; es la vía prevista para el simulacro** | En el sandbox tiene `owner` del proyecto (excepción ya documentada: sin organización no hay grupos), que incluye `container.clusters.connect`. Se conecta con `gcloud container clusters get-credentials <clúster> --region <región> --dns-endpoint`. En landing zone sería un grupo (`gcp-red-admins` o un grupo de break-glass), no una persona |
| `bnt-common-deploy` | **Técnicamente sí, mientras el endpoint esté abierto** | `roles/container.developer` incluye `container.clusters.connect` (comprobado con `gcloud iam roles describe roles/container.developer`) y en el sandbox el rol es de **todo el proyecto**. Hoy el workflow Build fija `CLUSTER=bnt-dev-app-gke`, así que no despliega en prod; un cambio al workflow fusionado en `main` sí podría. La cuenta solo se usa desde `main` y por `apply_actors` (Workload Identity) |
| Cualquier otra identidad sin `container.clusters.connect` | No | IAM la rechaza aunque llegue al endpoint |

Lo que **no** cambia al encenderlo:

- El **endpoint por IP sigue cerrado**: `master_authorized_cidrs` sigue vacío,
  0 redes autorizadas en los dos clústeres (lo cubren las pruebas de la raíz).
- **Binary Authorization** sigue aplicando: una imagen sin firma se rechaza
  igual, entre quien entre.
- El **despliegue normal de prod sigue siendo GitOps** (ADR 0014). Este
  interruptor es para simulacros y pruebas, no para desplegar.

### Deuda de esta sección

| Deuda | Motivo |
|---|---|
| Mientras está encendido, prod es alcanzable desde internet (con IAM) | Es la misma postura que dev, pero en prod. Hay que apagarlo al terminar el simulacro; nada lo apaga solo |
| `bnt-common-deploy` alcanza prod mientras está encendido | El rol es de proyecto (un solo proyecto en el sandbox). El comentario de `0-bootstrap/iam.tf` ("hoy, solo dev") vale solo con el interruptor apagado. En landing zone el permiso sería por entorno |
| Sin probar contra GCP | Que cambiar `allow_external_traffic` en un clúster de prod ya creado sea una actualización en sitio (sin recrear), que el `\|\| 'false'` se comporte igual en una corrida real de Actions y que la persona (o la cuenta de despliegue) conecte de verdad a prod |
