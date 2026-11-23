# ADR 0014 — GitOps para prod: el clúster jala sus manifiestos con Config Sync

- **Estado:** aceptada por el equipo; **probada a medias contra un clúster real** (22 nov 2026): el módulo se aplica y Config Sync se instala y arranca, pero no se llegó a ver el paquete aplicado por falta de cuota. Pendiente del visto bueno de Banorte.
- **Fecha:** 2026-11-22

## Contexto

El ADR 0013 deja que el pipeline entre al clúster de dev por su endpoint DNS.
Para prod eso no es aceptable: el punto de entrada quedaría alcanzable desde
internet. Hace falta desplegar en prod sin que nadie entre desde fuera.

## Decisión

En prod el flujo se invierte: **el clúster jala** lo que debe correr.

```
Build firma la imagen
  └─► publica un paquete con los manifiestos en Artifact Registry
        └─► un pull request cambia gitops_package_digest en 5-workloads/prod
              └─► el apply de prod (2 aprobaciones) apunta Config Sync a ese digest
                    └─► Config Sync, dentro del clúster, lo jala y lo aplica
```

| Pieza | Detalle |
|---|---|
| Módulo `config-sync` | Registra el clúster en la fleet, activa Config Sync y lo apunta a un paquete **por digest**. `prevent_drift`: lo cambiado a mano se revierte |
| Repositorio `bnt-common-config` (2-security) | Paquetes de manifiestos; CMEK y etiquetas inmutables. Separado del de imágenes para dar permisos distintos |
| Cuenta `bnt-prod-config-sync` | Solo lectura sobre ese repositorio; sin llaves, solo la usa el reconciliador de Config Sync por Workload Identity |
| Job `publicar-paquete` (workflow Build) | Empaqueta `app/demo/k8s` con el digest de la imagen firmada y lo sube con `oras`. No toca ningún clúster |
| `5-workloads/prod` | `gitops_package_digest`: `null` = sin GitOps; un digest = lo que corre prod |
| Pipeline | `gkehub.admin` para apply y `gkehub.viewer` para plan |

- **Promover a prod es un pull request** que cambia un digest. Pasa por las 2 aprobaciones que ya exige el pipeline y queda en el historial de Git.
- **Por qué Config Sync y no Argo CD o Flux:** se instala por la API de Google (fleet). Argo y Flux se instalan desde dentro del clúster, y Terraform no puede llegar al plano de control de prod.
- **Por qué `oras` y no `docker build`:** Config Sync pide una sola capa `tar` o `tar+gzip` con los manifiestos, sin imagen base. Los runners de GitHub no traen `oras`; lo instala la acción oficial `oras-project/setup-oras`, fijada por SHA.
- **Binary Authorization no estorba:** las imágenes del propio Config Sync (`gcr.io/config-management-release/**`) están en la política de sistema de Google, que la política del proyecto respeta (`global_policy_evaluation_mode = ENABLE`). Verificado contra la política real de us-central1 el 22 nov 2026.

## Alternativas

| Opción | Por qué no |
|---|---|
| Endpoint DNS con IAM (lo de dev) | Deja el punto de entrada de prod alcanzable desde internet |
| Argo CD / Flux | Hay que instalarlos desde dentro del clúster |
| Ejecutor propio dentro de la VPC | Una máquina más que mantener y parchar |
| Sincronizar desde Git | El repositorio es privado: pediría guardar un token o una llave SSH. Desde Artifact Registry no hay ningún secreto |

## Riesgos y deuda

| Riesgo o deuda | Motivo |
|---|---|
| **Falta ver el paquete aplicado** | Ver "Prueba del 22 de noviembre". Hay que repetirla con más cuota |
| El tipo de autenticación puede necesitar ajuste | Se usa `gcpserviceaccount`, que la instalación por fleet admite; la documentación de Google prefiere `k8sserviceaccount`, pero no lo lista para paquetes OCI instalados por fleet. Se sabrá al probar |
| Costo de Config Sync sin confirmar | No se encontró la página de precios; revisar antes de dejarlo encendido |
| La función Config Sync es una por proyecto | En sandbox todos los entornos comparten proyecto: solo prod la crea (`create_feature`) |
| El paquete no va firmado | Lo que se firma es la imagen; el paquete se fija por digest y solo entra por pull request |
| Un solo paquete, llamado `prod` | Cuando haya qa se publicará uno por entorno |
| dev sigue con despliegue directo (ADR 0013) | Sirve para iterar rápido. Se puede pasar a GitOps y cerrar su endpoint DNS |

## Prueba del 22 de noviembre de 2026 (parcial)

Se levantó prod en el sandbox sin Cloud SQL (Google no deja reusar durante unos
7 días el nombre de la base borrada ese mismo día en el simulacro de DR).

| Paso | Resultado |
|---|---|
| Red de prod (`3-networks/prod`) | ✅ 24 recursos en 1 min 23 s |
| Clúster + módulo `config-sync` (apply con `-target`) | ✅ 13 recursos en 5 min 30 s, sin errores de la API |
| Config Sync instalado por la fleet | ✅ versión 1.25.2; objeto `root-sync` creado con el paquete por digest |
| Pods de Config Sync | ✅ 5 de 6 en `Running` |
| `root-reconciler` (el que baja y aplica el paquete) | ❌ `Pending`: pedía un segundo nodo |
| Paquete aplicado en el clúster | ❌ no se llegó |
| Bloqueo real de una imagen sin firma (`ENFORCE`) | ❌ no se llegó |

**Causa:** la cuota `SSD_TOTAL_GB` de us-central1 es de 250 GB y cada nodo de
Autopilot usa 100 GB. Con dev encendido (1 o 2 nodos) a prod solo le cabe un
nodo, y Config Sync más la aplicación necesitan dos. Se pidió el aumento a
500 GB; no estaba aplicado al terminar la prueba.

**No es un fallo del diseño**, pero sí un hallazgo: con la cuota actual, dev y
prod no caben juntos en la misma región del sandbox.

Al destruir:

- El clúster de prod tiene `deletion_protection = true`; hubo que aplicar con `-var=deletion_protection=false` antes de `terraform destroy`.
- Quedaron 3 recursos de la red de prod (la VPC vacía, el rango y la conexión de Private Service Access): Google no libera esa conexión hasta horas después de borrar Cloud SQL. No cuestan. Se terminan con `terraform destroy` en `stages/3-networks/envs/prod`.
