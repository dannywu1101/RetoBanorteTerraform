# Evidencia — prueba de GitOps en prod (23 de noviembre de 2026)

Cierra la prueba que quedó a medias el 22 de noviembre (ADR 0014). Objetivo: ver, en un clúster real de prod, que Config Sync jala y aplica el paquete de manifiestos, y que una imagen sin firma se **bloquea** (no solo se registra).

**Resultado: las tres comprobaciones salieron.** Horas en UTC.

| Comprobación | Resultado |
|---|---|
| Pods de Config Sync | ✅ 6 de 6 listos |
| Paquete aplicado en el clúster | ✅ `Sync Completed`; el pod `demo` corre con la imagen firmada |
| Imagen sin firma | ✅ rechazada por Binary Authorization (`ENFORCE`); el pod no se creó |

## Por qué esta vez sí cupo

La cuota `SSD_TOTAL_GB` sigue en **250 GB**: el aumento a 500 no está aplicado. El 22 de noviembre dev ocupaba un nodo (100 GB) y a prod no le alcanzó. Hoy dev estaba sin cargas (0 nodos), así que prod tuvo toda la cuota.

Además, esta vez todo cupo en **un solo nodo** de prod: Config Sync y la aplicación. El 22 de noviembre el `root-reconciler` pedía un segundo nodo.

Sigue siendo cierto que, con 250 GB, dev con cargas y prod no caben a la vez en us-central1.

## Qué se levantó

Prod sin Cloud SQL (su nombre queda bloqueado unos 7 días si se borra).

| Paso | Hora | Duración | Resultado |
|---|---|---|---|
| Red de prod (`3-networks/envs/prod`) | 15:52:13 | 1 min 1 s | 21 recursos creados (3 ya existían) |
| Clúster + módulo `config-sync` (apply con `-target`) | 15:53:30 | 4 min 58 s | 13 recursos creados; el clúster, 3 min 49 s |
| Config Sync instalado por la fleet y paquete aplicado | 15:58:28 → 16:02:16 | unos 4 min | `root-reconciler` en `Running` y pod `demo` corriendo |
| Los 6 pods listos | 16:04:32 | unos 6 min desde el apply | El último fue una réplica del webhook de admisión |

Del inicio (15:52:13) a la aplicación corriendo en prod (16:02:16): **unos 10 minutos**.

Paquete usado: `bnt-common-config/prod@sha256:8b7cc7ad…6d82`, publicado por el workflow Build de ese mismo día. Se pasó con `-var gitops_package_digest`; el valor por defecto en `variables.tf` sigue en `null`.

Para mirar dentro del clúster se abrió `kubectl` a una sola IP (`master_authorized_cidrs` con /32) y se cerró al destruir.

## Evidencia

### 1. Pods de Config Sync

| Espacio | Pod | Estado |
|---|---|---|
| `config-management-system` | `root-reconciler` | 3/3 Running |
| `config-management-system` | `reconciler-manager` | 2/2 Running |
| `config-management-system` | `admission-webhook` (2 réplicas) | 1/1 Running cada una |
| `config-management-monitoring` | `otel-collector` | 1/1 Running |
| `resource-group-system` | `resource-group-controller-manager` | 2/2 Running |

### 2. Paquete aplicado

- `RootSync root-sync`: `Syncing=False (Sync Completed)`, y `lastSyncedCommit` igual al digest del paquete.
- En el espacio `app` aparecieron el `Deployment`, el `Service` y la cuenta `demo`, sin que nadie los aplicara desde fuera.
- El pod corre `bnt-common-images/demo@sha256:153ed2ca…75b1`, la imagen firmada por el Build.
- El tipo de autenticación `gcpserviceaccount` funcionó: el reconciliador bajó el paquete con la cuenta `bnt-prod-config-sync` por Workload Identity. Era una duda abierta del ADR.

### 3. Imagen sin firma bloqueada

Dos intentos con `kubectl run`, los dos rechazados en la admisión (`VIOLATES_POLICY`); no quedó ningún pod.

| Imagen | Respuesta de Binary Authorization |
|---|---|
| `docker.io/library/nginx:1.27` (por etiqueta) | `denied by Binary Authorization default admission rule … Expected digest with sha256 scheme, but got tag` |
| Una imagen pública por digest | `denied by attestor …/bnt-common-build-attestor: No attestations found that were valid and signed by a key trusted by the attestor` |

El segundo digest es arbitrario: la admisión decide antes de descargar la imagen, así que lo que prueba es que un digest sin firma del attestor no entra.

### 4. Extra: cambios a mano sobre lo que gestiona Config Sync

| Cambio a mano | Qué pasó |
|---|---|
| Borrar el `Service` | **Rechazado** por el webhook de Config Sync: "not authorized to delete managed resource" |
| Escalar el `Deployment` a 0 réplicas | **Aceptado, pero revertido**: volvió a 1 réplica en menos de 20 s (se probó dos veces) |

Es decir: `prevent_drift` bloquea borrar un recurso gestionado; un cambio de réplicas no se bloquea, se corrige solo.

## Lo que no se probó

- **Por el pipeline.** Todo se aplicó con Terraform local. Promover por pull request (`gitops_package_digest` en `variables.tf`) con las 2 aprobaciones sigue sin ejecutarse.
- **Cambiar de un digest a otro** en un clúster ya sincronizado (una actualización real).
- **Con Cloud SQL y la aplicación conectada a la base.** Prod se levantó sin base.
- **Los registros de auditoría** del rechazo en Cloud Logging: se vio el rechazo en `kubectl`, no se consultó el log.
- **El costo de Config Sync.** Sigue sin confirmar.

## Limpieza

Ver la tabla al final del ADR 0014 ("Prueba del 23 de noviembre").
