# ADR 0013 — El pipeline despliega en dev por el endpoint DNS de GKE

- **Estado:** aceptada para dev; **modelo de prod abierto** (pregunta para Banorte).
- **Fecha:** 2026-11-22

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
| **Modelo de despliegue de prod sin definir** | Depende de lo que exija Banorte. La recomendación del equipo es GitOps |
| En sandbox, `container.developer` es de todo el proyecto | Hay un solo proyecto. Hoy solo alcanza dev, que es el único clúster con el endpoint abierto. En landing zone el permiso se daría por entorno |
| Sin límite por espacio de nombres | La cuenta de despliegue puede tocar cualquier carga del clúster. Limitarla pide RBAC de Kubernetes administrado por Terraform |
| Un pod de demostración queda corriendo en dev | Autopilot lo cobra (0.25 vCPU y 512 Mi). Se apaga con `kubectl -n app scale deployment/demo --replicas=0` o borrando el espacio `app` |
| El perímetro VPC Service Controls podría restringir este acceso | Necesita la organización de Banorte |
