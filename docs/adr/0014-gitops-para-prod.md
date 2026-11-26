# ADR 0014 — GitOps para prod: el clúster jala sus manifiestos con Config Sync

- **Estado:** aceptada por el equipo; **probada contra un clúster real de prod** (23 nov 2026): Config Sync aplicó el paquete y una imagen sin firma fue bloqueada. Aplicada con Terraform local; falta hacerlo por el pipeline con sus aprobaciones. Pendiente del visto bueno de Banorte.
- **Actualización (26 nov 2026):** promovida **por el pipeline** con aprobación (PR #125, issue #128): paquete aplicado e imagen sin firma bloqueada; cambio de digest (PR #129) convergió en 37 s. Ver `docs/runbooks/levantamiento-prod-2026-11-25.md`. Falta la ruta con 2 aprobaciones de personas distintas.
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
| ~~Falta ver el paquete aplicado~~ | Visto el 23 de noviembre (ver "Prueba del 23 de noviembre") |
| Falta promover por el pipeline | La prueba se aplicó en local. El pull request que cambia el digest, con sus 2 aprobaciones, no se ha ejecutado |
| Falta probar una actualización | Cambiar de un digest a otro en un clúster ya sincronizado |
| ~~El tipo de autenticación puede necesitar ajuste~~ | `gcpserviceaccount` funcionó en la prueba del 23 de noviembre: el reconciliador bajó el paquete por Workload Identity |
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

## Prueba del 23 de noviembre de 2026 (completa)

Evidencia: `docs/runbooks/prueba-gitops-prod-2026-11-23.md`. Prod se levantó
otra vez sin Cloud SQL, con Terraform local.

| Paso | Resultado |
|---|---|
| Red de prod | ✅ 21 recursos en 1 min 1 s (3 ya existían) |
| Clúster + módulo `config-sync` | ✅ 13 recursos en 4 min 58 s |
| Pods de Config Sync | ✅ 6 de 6 listos, unos 6 min después del apply |
| `root-reconciler` | ✅ `Running`; esta vez cupo en un solo nodo |
| Paquete aplicado en el clúster | ✅ `Sync Completed`; el pod `demo` corre con la imagen firmada, unos 10 min después de empezar |
| Bloqueo real de una imagen sin firma (`ENFORCE`) | ✅ rechazada por Binary Authorization, por etiqueta y por digest |
| Cambio a mano sobre lo gestionado | Borrar el `Service`: rechazado por el webhook. Escalar el `Deployment` a 0: aceptado y revertido en menos de 20 s |

**Por qué cupo:** la cuota `SSD_TOTAL_GB` sigue en 250 GB (el aumento no está
aplicado), pero dev estaba sin cargas y con 0 nodos. Con dev con cargas y prod
a la vez sigue sin caber.

Al destruir: clúster, Config Sync y membresía de la fleet borrados (13
recursos, 6 min 4 s, tras quitar `deletion_protection`). Quedaron los mismos 3
recursos de la red de prod (VPC vacía, rango y conexión de Private Service
Access), que Google no libera hasta horas después de borrar un Cloud SQL. Se
terminan con `terraform destroy` en `stages/3-networks/envs/prod`.
