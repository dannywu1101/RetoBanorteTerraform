# ADR 0014 — GitOps para prod: el clúster jala sus manifiestos con Config Sync

- **Estado:** aceptada por el equipo; **código y pruebas listos, sin probar contra un clúster real** (prod no está desplegado). Pendiente del visto bueno de Banorte.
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
| **Sin probar contra un clúster real** | prod solo se levanta para simulacros. Las pruebas usan proveedor simulado. Hay que levantar prod, aprobar un digest y ver el paquete aplicado |
| El tipo de autenticación puede necesitar ajuste | Se usa `gcpserviceaccount`, que la instalación por fleet admite; la documentación de Google prefiere `k8sserviceaccount`, pero no lo lista para paquetes OCI instalados por fleet. Se sabrá al probar |
| Costo de Config Sync sin confirmar | No se encontró la página de precios; revisar antes de dejarlo encendido |
| La función Config Sync es una por proyecto | En sandbox todos los entornos comparten proyecto: solo prod la crea (`create_feature`) |
| El paquete no va firmado | Lo que se firma es la imagen; el paquete se fija por digest y solo entra por pull request |
| Un solo paquete, llamado `prod` | Cuando haya qa se publicará uno por entorno |
| dev sigue con despliegue directo (ADR 0013) | Sirve para iterar rápido. Se puede pasar a GitOps y cerrar su endpoint DNS |
