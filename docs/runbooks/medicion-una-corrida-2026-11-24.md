# Evidencia — dev, qa y prod en una sola corrida del pipeline (24 de noviembre de 2026)

Objetivo 1 de CLAUDE.md: desplegar la plataforma desde cero en **menos de 90 minutos** con un solo pipeline.

Cuarta medición. La anterior (`medicion-completa-2026-11-23.md`) levantó los tres entornos, pero prod se aplicó en local. Esta es la primera en la que **el workflow Apply crea dev, qa y prod en una sola corrida**, con las dos etapas de aprobación de prod.

**Resultado medido: 73 recursos creados en 22 min 32 s de reloj. De eso, 20 min 50 s son de máquina y 1 min 42 s de espera a las dos aprobaciones.**

No es "todo desde cero". Lo que no partió de cero está en [Límites](#límites-de-esta-medición). Todas las horas son UTC.

## Resumen

| Dato | Valor |
|---|---|
| Corrida | 45339795988, workflow Apply lanzado a mano sobre `main` (`c51de71`) |
| Inicio y fin | 06:21:03 – 06:43:35 |
| Tiempo de reloj | 22 min 32 s |
| Espera humana (2 aprobaciones) | 1 min 42 s |
| Tiempo de máquina | 20 min 50 s |
| Recursos creados | 73: dev 14, qa 20, red de prod 21, cómputo y datos de prod 18 |
| Resultado | `success` en los 12 jobs |

## Cómo se preparó

| Paso | Detalle |
|---|---|
| Variables del repo | `TF_ROOTS` con 8 raíces (las 5 habituales más `qa`, `prod` y `workloads-prod`); `PROD_MIN_APPROVALS=1`; `PROD_ALLOW_SELF_APPROVAL=true`; `PROD_SQL_NAME_SUFFIX=c` |
| Red de qa | Destruida antes de lanzar (20 recursos), para que la corrida la creara de cero. Existía por los intentos cancelados |
| Cómputo de dev | Destruido antes de lanzar: 14 recursos en 5 min 15 s, con `-target` sobre todo menos `module.sql`. Cloud SQL de dev no se tocó |
| Red de prod | Se intentó borrar sus 3 restos a las 02:11 y Google lo rechazó ("Producer services ... are still using this connection"). **Partió de 21 de 24 recursos** |
| Fase 3 | Memorystore, Cloud Run y el balanceador interno, apagados |
| Estado previo | `main` limpio, sin pull requests abiertos ni corridas en curso |

**Aprobación reducida.** En operación normal prod pide 2 aprobaciones de personas distintas a quien lanza (ADR 0007). Aquí se redujo a 1 y se permitió que aprobara quien lanzó, con las variables `PROD_MIN_APPROVALS` y `PROD_ALLOW_SELF_APPROVAL`. Aprobó una sola persona las dos veces. Esta medición **no** demuestra el flujo con 2 aprobadores.

**Sufijo de Cloud SQL.** Los nombres `bnt-prod-app-sql` y `bnt-prod-app-sql-b` siguen bloqueados por Google tras haberse borrado. El pipeline recibió el sufijo `c` por la variable del repo `PROD_SQL_NAME_SUFFIX` (PR #68) y creó `bnt-prod-app-sql-c` y su réplica `bnt-prod-app-sql-c-dr`. Es la primera corrida real que comprueba ese camino.

## Tiempos por job

Tiempo de máquina y espera humana, por separado.

| Job | Inicio–fin | Máquina | Espera humana | Resultado |
|---|---|---|---|---|
| security | 06:21:07–06:21:31 | 24 s | | sin cambios |
| shared | 06:21:33–06:21:53 | 20 s | | sin cambios |
| observability | 06:21:33–06:21:48 | 15 s | | sin cambios |
| dev | 06:21:55–06:22:14 | 19 s | | sin cambios |
| workloads-dev | 06:22:16–06:26:50 | 4 min 34 s | | **14 creados** |
| qa | 06:26:52–06:28:28 | 1 min 36 s | | **20 creados** |
| prod-plan | 06:28:31–06:28:49 | 18 s | | plan de la red de prod |
| prod-approval | 06:28:51–06:29:41 | | 50 s | aprobado (issue #71) |
| prod-apply | 06:29:43–06:30:51 | 1 min 8 s | | **21 creados** |
| workloads-prod-plan | 06:30:53–06:31:09 | 16 s | | plan de cómputo y datos |
| workloads-prod-approval | 06:31:12–06:32:04 | | 52 s | aprobado (issue #72) |
| workloads-prod-apply | 06:32:06–06:43:34 | 11 min 28 s | | **18 creados** |

- `shared` y `observability` corren en paralelo; por eso la suma de las duraciones no da el tiempo de reloj.
- El tiempo de máquina (20 min 50 s) es el de reloj menos las dos esperas. Incluye los segundos que GitHub tarda en arrancar cada job.
- Hasta pedir la primera aprobación pasaron 7 min 48 s (06:21:03 a 06:28:51).

Las aprobaciones se dieron comentando `approve` en el issue: la primera a los 45 s de abrirse, la segunda a los 35 s.

Lo que más pesa dentro de `workloads-prod-apply` (se crean en paralelo):

| Recurso | Tiempo de creación |
|---|---|
| Clúster GKE Autopilot de prod | 7 min 55 s |
| Réplica de Cloud SQL en us-east4 | 7 min 31 s (empieza cuando existe la principal) |
| Cloud SQL principal, con alta disponibilidad | 3 min 36 s |

## Dos intentos anteriores, cancelados: no cuentan

Antes de esta corrida hubo dos intentos el mismo día. Los dos se cancelaron solos porque el issue de aprobación de la red de prod caducó a los 60 minutos sin respuesta. **Prod no se tocó en ninguno y ninguno entra en la medición.**

| Corrida | Lanzada | Máquina hasta pedir la aprobación | Qué pasó |
|---|---|---|---|
| 45318208122 | 03:15:23 | 8 min 10 s | Issue #69 caducó a las 04:23; un `approve` llegó 20 min tarde |
| 45329620956 | 04:54:38 | 10 min 40 s | Issue #70 caducó a las 06:05, sin comentarios |

Dato que dejan: el tramo de dev y qa tardó 8 min 10 s, 10 min 40 s y 7 min 48 s en las tres corridas. La diferencia está en el clúster de dev (5 min 25 s, 7 min 36 s y 4 min 34 s el job `workloads-dev`).

Lo que enseñan sobre el pipeline:

- El límite de 60 minutos del paso de aprobación corta la corrida entera; no hay forma de aprobar después.
- Tras cada cancelación quedaron creados el cómputo de dev y la red de qa, y hubo que destruirlos otra vez para repetir.
- El aviso de que hay un issue por aprobar depende de que alguien lo esté mirando. Las notificaciones de GitHub no se usaron.

## Comprobaciones con prod arriba

Hechas entre las 06:44 y las 06:46, solo de lectura. Los resultados están en `docs/runbooks/evidencia-2026-11-24/`.

| Comprobación | Resultado medido |
|---|---|
| `terraform plan` en las 9 raíces, en local | **"No changes" en las 9** (`plan-9-raices.txt`) |
| Clústeres | `bnt-dev-app-gke` y `bnt-prod-app-gke` en `RUNNING`, sin cargas |
| Cloud SQL | dev `RUNNABLE`; prod `RUNNABLE` y `REGIONAL`; réplica `RUNNABLE` en us-east4 |
| Redes | hub, dev, qa y prod existen a la vez |
| `upload-artifact` y `download-artifact` (PR #41) | Los 4 pasos en `success`; la corrida tiene **0 anotaciones** |

Sobre los artifacts: es la primera vez que esas dos acciones corren en una corrida real (solo se usan en la ruta de prod). No dan el aviso de Node.js 20. `download-artifact` sí escribe en su log, las dos veces, una advertencia interna de Node (`[DEP0005] DeprecationWarning: Buffer() is deprecated`). No aparece como anotación ni afecta el resultado.

No se desplegó la aplicación ni se probó tráfico: los dos clústeres quedaron sin cargas.

### Inventario de activos con prod desplegado (objetivo 2)

`scripts/inventario-activos.sh`, 06:44:47 a 06:45:44. Reporte en `inventario-activos-con-prod.txt`. Es la primera medición del inventario con qa y prod desplegados; las del 23 de noviembre solo tenían dev.

| Dato | Valor |
|---|---|
| Activos en el inventario | 1973 |
| Recursos en el estado | 297, en 9 raíces |
| Administrados | 131 |
| Objetos de Kubernetes | 1275 |
| Derivados (los crea Google o el pipeline a partir de algo administrado) | 567 |
| Entradas viejas del índice | 0 |
| **Sin administrar** | **0** |
| Permisos de proyecto | 60 de 60 del estado coinciden |
| Permisos fuera del estado | 18 de agentes de Google y el `owner` de una persona |

El 0 vale para lo que el script compara y solo en el sandbox. Sigue **sin comparar** lo mismo que el 23 de noviembre: permisos por recurso, reglas dentro de las políticas de firewall, objetos de Kubernetes y quién habilitó cada API (33 APIs están encendidas fuera de Terraform). El `owner` personal sigue ahí.

## Límites de esta medición

Lo de arriba es **medido**. Esto es lo que la corrida **no** demuestra.

| Pieza | Por qué | Dato disponible |
|---|---|---|
| `0-bootstrap` y KMS (`2-security`) | No parten de cero: las llaves no se pueden borrar. El job `security` corrió sin cambios | Ninguno. Haría falta un proyecto nuevo |
| Red del hub (`shared`) y red de dev | No se destruyeron | La red de qa, con el mismo módulo que dev, tardó 1 min 36 s |
| Red de prod | Partió de 21 de 24 recursos: Google no suelta la conexión de Private Service Access | 1 min 8 s para los 21 |
| Cloud SQL de dev | No se destruyó (el nombre quedaría bloqueado unos 7 días) | El de prod, con HA, tardó 3 min 36 s |
| `6-observability` | No se destruyó | Ninguno |
| Cómputo de qa | No existe `5-workloads/envs/qa` | Ninguno |
| Aprobación con 2 personas | Se redujo a 1 para esta medición | La espera fue de 50 s y 52 s con la persona atenta; en los dos intentos anteriores pasó de 60 min |
| Aplicación | No se desplegó; el workflow Build es otro | Build medido el 23 nov: de 51 s a unos 4 min |
| Pruebas y linters del CI | Corren en el pull request, no en el Apply | Unos 3 min por corrida |
| Servicios de la Fase 3 | Apagados | Tiempos en el ADR 0018 |

**Estimación** (no medición): sumando lo medido aquí (20 min 50 s), el CI (~3 min), el Build (~4 min) y lo que no partió de cero —redes del hub y de dev, Cloud SQL de dev, KMS, bootstrap y observabilidad, del orden de 10 min—, el total quedaría cerca de 40 minutos de máquina. Sigue lejos del límite de 90, pero es una estimación: solo un proyecto nuevo lo confirma.

## Limpieza

Hecha entre las 06:47 y las 06:57, en local.

| Qué | Resultado |
|---|---|
| Variables del repo | Restauradas a las 06:47:10: `TF_ROOTS` vuelve a sus 5 raíces y se borraron `PROD_MIN_APPROVALS`, `PROD_ALLOW_SELF_APPROVAL` y `PROD_SQL_NAME_SUFFIX`. Prod vuelve a pedir 2 aprobaciones |
| Cómputo y datos de prod (18 recursos) | Destruidos en 5 min 10 s (06:47:46 a 06:52:56). Antes hubo que aplicar con `deletion_protection=false` (4 recursos cambiados, 31 s): el pipeline crea prod protegido |
| Red de prod | Destruidos 21 de 24. Quedan **los mismos 3 recursos** (VPC vacía, rango y conexión de Private Service Access), con el mismo error de Google: "Producer services ... are still using this connection" |
| Red de qa (20 recursos) | Destruida. El primer intento dejó 3 por un error pasajero ("peering operation in progress"); el segundo, un minuto después, los borró. Pasó igual las tres veces que se destruyó qa ese día |
| Nombres de Cloud SQL | `bnt-prod-app-sql-c` y `bnt-prod-app-sql-c-dr` quedan bloqueados unos 7 días. La próxima vez hay que usar otro sufijo |

Al terminar (06:57), `terraform plan` dijo **"No changes" en las 5 raíces del pipeline**. Quedan desplegados el hub, dev (cómputo recreado, sin cargas, y su Cloud SQL) y los 3 restos de la red de prod. El pod `demo` no está: vuelve con el próximo Build.

## Qué habría que cambiar

Nada de esto está hecho.

| Hallazgo | Propuesta |
|---|---|
| El límite de 60 minutos de la aprobación tiró dos corridas | Subir `timeout-minutes` de los dos jobs de aprobación, o avisar por un canal que la gente sí mire |
| Tras una corrida cancelada quedan dev y qa creados | Documentarlo en el runbook de operación: no es un fallo, pero hay que saberlo |
| El pipeline crea prod con protección de borrado y no puede destruirlo | Es lo correcto para prod. En el sandbox obliga a aplicar en local con `deletion_protection=false` antes de cada limpieza |
| Destruir qa falla siempre la primera vez | Reintentar; o hacer que la conexión de Private Service Access espere al borrado del peering |
| Los 3 restos de la red de prod no se van | Sin solución desde Terraform. Solo un proyecto nuevo mide la red de prod desde cero |
