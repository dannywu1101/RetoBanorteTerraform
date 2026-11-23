# Evidencia — medición con dev, qa y prod (23 de noviembre de 2026)

Objetivo 1 de CLAUDE.md: desplegar la plataforma desde cero en **menos de 90 minutos** con un solo pipeline.

Tercera medición. Las anteriores (`medicion-pipeline-2026-11-22.md` y `medicion-pipeline-2026-11-23.md`) solo recreaban el cómputo de dev. Esta levanta **los tres entornos**.

**Resultado medido: 73 recursos creados de cero en 20 min 21 s** (suma de los tres tramos; 21 min 0 s de reloj contando las pausas entre tramos). dev y qa por el pipeline; prod con Terraform en local.

No es todavía "todo desde cero con un solo pipeline". Lo que falta está al final, y hay un hallazgo del pipeline que explica por qué prod no pasó por él.

## Resumen

| Tramo | Cómo | Recursos creados | Tiempo medido |
|---|---|---|---|
| dev (cómputo) + qa (red) | Workflow Apply, una corrida | 34 | 7 min 46 s |
| prod — red | Terraform local | 21 | 1 min 9 s |
| prod — GKE, Cloud SQL con HA y réplica en us-east4 | Terraform local | 18 | 11 min 26 s |
| **Total** | | **73** | **20 min 21 s** |

Al terminar, `terraform plan` dijo **"No changes" en las 9 raíces** y los tres entornos estuvieron arriba a la vez.

## Antes de empezar

| Comprobación | Resultado |
|---|---|
| `main` limpio; último Apply en verde | Sí (merge del PR #26, sin cambios) |
| `terraform plan` en las 6 raíces del pipeline | "No changes" en todas (60 s en total, en local) |
| Plan de qa | 20 por crear (qa nunca se había desplegado) |
| Plan de la red de prod | 21 por crear; 3 ya existían |

Se destruyó el cómputo de dev (14 recursos, 5 min 16 s): clúster GKE, bucket, cuentas, permisos y el usuario IAM de la base. Cloud SQL de dev se dejó fuera con `-target`, igual que en las mediciones anteriores.

Se intentó borrar los 3 restos de la red de prod (VPC, rango y conexión de Private Service Access) y Google lo rechazó: sigue sin liberar la conexión desde que se borró el Cloud SQL de prod el 22 de noviembre. Por eso la red de prod se midió con 21 de sus 24 recursos.

## Tramo 1 — pipeline: dev y qa

Workflow Apply lanzado a mano sobre `main`, con `qa` agregado a la variable `TF_ROOTS`. Corrida 45198487828. Horas en UTC.

| Job | Inicio–fin | Duración | Resultado |
|---|---|---|---|
| security | 14:50:19–14:50:44 | 25 s | sin cambios |
| observability | 14:50:46–14:51:01 | 15 s | sin cambios |
| shared | 14:50:46–14:51:04 | 18 s | sin cambios |
| dev | 14:51:06–14:51:23 | 17 s | sin cambios |
| workloads-dev | 14:51:25–14:56:18 | 4 min 53 s | **14 creados** (el clúster, 4 min 11 s) |
| qa | 14:56:20–14:58:01 | 1 min 41 s | **20 creados** (VPC, subredes, NAT, firewall, DNS, peering) |

**Total del pipeline (14:50:16–14:58:02): 7 min 46 s.**

## Tramo 2 — prod, en local

| Raíz | Inicio | Duración | Resultado |
|---|---|---|---|
| `3-networks/envs/prod` | 14:58:36 | 1 min 9 s | **21 creados** |
| `5-workloads/envs/prod` | 14:59:48 | 11 min 26 s | **18 creados** |

Fin: 15:11:14. Dentro de `5-workloads/envs/prod`, lo que más pesa (se crean en paralelo):

| Recurso | Tiempo de creación |
|---|---|
| Cloud SQL principal, con alta disponibilidad | 3 min 48 s |
| Clúster GKE Autopilot | 7 min 3 s |
| Réplica de Cloud SQL en us-east4 | 7 min 31 s (empieza cuando existe la principal) |

Cloud SQL de prod se creó como `bnt-prod-app-sql-b`: el nombre original sigue bloqueado por Google unos 7 días tras el borrado del 22 de noviembre. Para eso se agregó la variable `sql_name_suffix` (PR #26).

## Comprobaciones al terminar

| Comprobación | Resultado medido |
|---|---|
| `terraform plan` en las 9 raíces | "No changes" en todas |
| Clústeres | `bnt-dev-app-gke` y `bnt-prod-app-gke` en `RUNNING` |
| Cloud SQL | dev `RUNNABLE`; prod `RUNNABLE` y `REGIONAL`; réplica `RUNNABLE` en us-east4 |
| Redes | hub, dev, qa y prod existen a la vez |

No se desplegó la aplicación ni se probó tráfico: los clústeres quedaron sin cargas.

## Hallazgo: el pipeline no puede levantar prod desde cero en una corrida

Por esto prod se midió en local y no por el pipeline.

1. **Orden de los planes.** El job `prod-plan` planea la red de prod y `workloads-prod` juntos, antes de aplicar la red. Con la red sin crear, su estado no tiene salidas y el plan de `workloads-prod` falla al buscar la subred. Hoy harían falta dos corridas: una para la red y otra para el cómputo.
2. **Aprobaciones.** El paso de aprobación excluye a quien lanza la corrida. Con 3 aprobadores, los otros 2 tienen que aprobar, y serían 4 aprobaciones para las dos corridas.

Corregido después de esta medición: prod pasa por el pipeline en dos etapas, cada una con su plan y sus aprobaciones (ADR 0007, "Cambio del 23 de noviembre"). El punto 2 sigue igual a propósito: quien lanza no aprueba. Probado a medias el mismo día (corrida 45207303782): con la red ya creada, el pipeline saltó su aprobación y planeó `workloads-prod` sin error. Falta repetir la medición completa con prod por el pipeline y sus 4 aprobaciones.

## Qué falta para "todo desde cero con un solo pipeline"

Lo de arriba es **medido**. Lo de esta tabla **no se midió** en esta corrida.

| Pieza | Por qué no | Dato disponible |
|---|---|---|
| `0-bootstrap` y KMS (`2-security`) | Las llaves no se pueden borrar; no parten de cero en este proyecto | Ninguno. Haría falta un proyecto nuevo |
| Red del hub (`shared`) y red de dev | No se destruyeron: dev depende de ellas y la conexión de Private Service Access tarda horas en liberarse | La red de qa, que usa el mismo módulo que dev, tardó 1 min 41 s |
| Cloud SQL de dev | No se destruyó (nombre bloqueado 7 días) | Ninguno para dev. El de prod, con HA, tardó 3 min 48 s |
| `6-observability` | No se destruyó | Ninguno |
| Cómputo de qa | No existe `5-workloads/envs/qa` | Ninguno |
| prod por el pipeline | Hallazgo de arriba | Medido en local: 12 min 35 s |
| Espera de las 2 aprobaciones de prod | Depende de personas | No medible |
| Aplicación y servidor LLM | El pod `demo` y el LLM estaban apagados a propósito | Medición de la mañana: Build en 4 min; LLM listo en 3 min 33 s |
| Pruebas y linters del CI | Corren en el pull request, no en el Apply | 1 min 50 s a 2 min 37 s por corrida |

**Estimación** (no medición): sumando lo medido aquí (20 min 21 s), las pruebas del CI (~2.5 min), el Build (~4 min) y lo no medido —redes del hub y de dev, Cloud SQL de dev, KMS y bootstrap, del orden de 10 min más—, el total quedaría cerca de **35 a 40 minutos**, sin contar la espera humana de las aprobaciones. Dentro de la meta de 90, pero el total no está medido de punta a punta.

## Limpieza

Al terminar se restauró `TF_ROOTS` a sus 5 raíces y se destruyeron qa y prod.

| Qué | Resultado |
|---|---|
| Cómputo y datos de prod (18 recursos) | Destruidos en 6 min 1 s |
| Red de qa (20 recursos) | Destruida. El primer intento dejó 3 por un error pasajero ("operación de peering en curso", corría a la vez que prod); el segundo los borró |
| Red de prod | Quedan **3 recursos** (VPC vacía, rango y conexión de Private Service Access): Google no los suelta hasta horas después de borrar Cloud SQL. Terminar con `terraform destroy` en `stages/3-networks/envs/prod` |
| Nombres de Cloud SQL | `bnt-prod-app-sql-b` y su réplica quedan bloqueados unos 7 días; la próxima vez hay que usar otro sufijo |

dev queda como estaba antes de la medición, con el clúster recreado y sin cargas.
