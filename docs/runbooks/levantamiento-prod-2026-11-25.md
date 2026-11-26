# Levantamiento de prod del 25 y 26 de noviembre de 2026

Corrida completa de prod por el pipeline, con GitOps, cambio de digest,
inventario ampliado y simulacro de DR con carga. Todo lo de este documento es
**MEDIDO** salvo donde dice ESTIMADO. Horas en UTC.

Evidencia: `docs/runbooks/evidencia-2026-11-26/` (resultado del simulacro,
congelamiento de la réplica, inventario con prod). Los registros completos del
simulacro (unos 4 MB) se guardaron fuera del repo.

## Condiciones (límites que hay que citar)

- Aprobación de prod reducida a **1 persona que además lanzó la corrida**
  (`PROD_MIN_APPROVALS=1`, `PROD_ALLOW_SELF_APPROVAL=true`): no demuestra el
  flujo de 2 personas distintas (ADR 0007).
- Sufijo de Cloud SQL `d` (`bnt-prod-app-sql-d` y `-d-dr` quedan bloqueados ~7 días).
- La red de prod partió de 21 de sus recursos (los 3 restos de PSA existían).
- `0-bootstrap`, KMS, hub y red de dev no partieron de cero.
- Backup and DR **no** se encendió (riesgo del PITR con réplica, PR #109).

## 1. Levantamiento por el pipeline

Prod se levantó en dos corridas del workflow Apply, porque el #121 se fusionó
con `prod` ya en `TF_ROOTS`:

| Corrida | Etapa | Recursos | Tiempo |
|---|---|---|---|
| 45721746095 (merge #121) | red de prod | 22 creados | 1 min 9 s |
| | aprobación de la red (issue #126) | — | 1 min 16 s de espera |
| | cómputo y datos | 19 creados | 11 min 21 s (GKE 7 min 38 s; Cloud SQL con HA 3 min 37 s; réplica en us-east4 7 min 31 s) |
| | aprobación de cómputo (issue #127) | — | 10 min 6 s de espera |
| 45721979484 (merge #125) | clúster de DR + GitOps | 14 creados | 5 min 5 s (clúster de DR 4 min 18 s) |
| | aprobación (issue #128) | — | 51 s de espera |

- El cambio del #121 (Service Account User por cuenta, no de proyecto) **funcionó
  creando clústeres desde cero**: el permiso por cuenta se creó en 4 s y ningún
  clúster falló por propagación de IAM.
- Antes, el Apply del #109 falló la primera vez porque el agente de servicio de
  Backup and DR aún no existía al dar el permiso sobre la llave; al relanzarlo
  pasó (demora de propagación de Google). En un proyecto nuevo puede repetirse.

## 2. GitOps (paso a)

- Paquete digest 1 (`sha256:ddf21807…`, Build 45718833508) aplicado: `root-sync`
  en ese digest, sin errores; pod `demo` con la imagen firmada `demo@sha256:06137f69…`.
- **Bloqueo por cuota:** el `root-reconciler` quedó 1 h en `Pending` con
  `FailedScaleUp … GCE quota exceeded`: el SSD de us-central1 iba en 200 de
  250 GB (un nodo de prod y **el nodo de dev, que Autopilot no retiró aunque
  `demo` estaba en 0 réplicas**). Se destruyó en local el clúster GKE de dev
  (2 recursos, 5 min 5 s; Cloud SQL de dev intacto) y se quitó `workloads-dev`
  de `TF_ROOTS` durante el levantamiento. El tiempo de sincronización de esta
  primera aplicación **no es válido** por ese bloqueo.
- **Imagen sin firma bloqueada** por Binary Authorization en prod, por etiqueta
  (`nginx:1.27-alpine`) y por digest (`nginx@sha256:65645c7b…`):
  `denied by Binary Authorization default admission rule … denied by attestor bnt-common-build-attestor`.

## 3. Cambio de digest (paso b)

PR #129 (digest 2, `sha256:e0fa01d8…`, imagen `4b132abf…`), corrida 45736154387:

| Tramo | Tiempo |
|---|---|
| Apply de `workloads-prod` (1 cambio en sitio en Config Sync) | 18 s |
| Fin del Apply → pod nuevo en `Running` y listo | **37 s** |

## 4. Inventario ampliado con prod (paso d)

`scripts/inventario-activos.sh`, 01:36–01:40, con los dos clústeres de prod.

- 2159 activos; 314 recursos en el estado de 10 raíces.
- Permisos de proyecto: 65 en el estado, 65 coinciden.
- **Permisos por recurso: 59 administrados, 0 sin administrar.**
- **Reglas de las políticas de firewall: 17 administradas, 0 sin administrar.**
- El script reporta 45 "sin administrar"; **ninguno creado a mano**, son huecos
  del script: 7 llaves `SYSTEM_MANAGED` de Google (0 `USER_MANAGED`, medido el
  25 nov), 8 métricas de logs creadas por Terraform (#89) que no reconoce, 4
  funciones de fleet que crea GKE, 26 objetos de Kubernetes que instala Config
  Sync, y 1 entrada vieja del índice (grupo de nodos del clúster de dev borrado).
- Deuda: enseñar al script esos cuatro casos.

## 5. Simulacro de DR con carga (paso c)

Procedimiento: `docs/runbooks/simulacro-dr-con-carga.md`.

### Tabla (bloqueo 3, excepción documentada)

- Contraseña temporal de `postgres` puesta por la API de Cloud SQL (sin pasar por
  el historial ni la lista de procesos) a las 01:42:00 y cambiada por una al
  azar que nadie conoce a las 01:42:31: **una contraseña conocida existió 31 s**.
- `drill_writes` creada y `SELECT, INSERT` para el usuario IAM de la app
  (comprobado con `\dp`).

### Línea de tiempo

| Hora | Evento |
|---|---|
| 01:42:48 | Carga aplicada en las dos regiones (en us-east4 los pods arrancaron a las 01:47:25) |
| 01:58:12.7 → 01:58:34.2 | Corte: `--no-enable-database-replication` en la réplica (`T_corte` y `T_congelado`) |
| 01:58:49 y 01:59:02 | LSN aplicado congelado (`0/78024970`) pero **LSN recibido siguió avanzando** (`0/7802C320` → `0/7802FE10`) |
| 01:59:27 | `demo` desplegado en el clúster de DR |
| 01:59:32.2 → 01:59:59.9 | Promoción de la réplica: **27.7 s** |
| 02:00:30 | Escritor y tráfico de DR en verde; carga de us-central1 borrada |

### Resultado (`scripts/simulacro_medir.py`, ventana de 900 s)

| Medida | Valor | Meta |
|---|---|---|
| RTO de la app (primera 2xx en DR) | **87.7 s** | ≤ 4 h: cumple |
| RTO de los datos (primer INSERT en la promovida) | **93.6 s** | ≤ 4 h: cumple |
| Solicitudes fallidas en la ventana | 438 de 4500 (**9.73 %**) | — |
| Fallidas antes del corte | 0 de 4577 | — |
| RPO | 0 filas perdidas de 2350, **NO VÁLIDO** | ≤ 15 min |

**Por qué el RPO no vale:** deshabilitar la replicación pausa la aplicación del
WAL, pero la réplica siguió recibiéndolo; al promover aplicó **173 filas
escritas después del congelamiento**. El "0 perdidas" es efecto de cómo se
simuló el corte, no de una caída. Para un RPO válido hay que cortar la red de la
réplica o detener la primaria de verdad (no ensayado). El 9.73 % son las
solicitudes a us-east4 durante los ~88 s que tardó `demo` en arrancar allá: no
hay punto de entrada común a las dos regiones (bloqueo 5).

## 6. Restauración de respaldo (paso e)

**No se hizo.** Backup and DR no estaba encendido y restaurar a la misma
instancia exige borrar o promover la réplica. La alternativa (respaldo nativo a
una instancia nueva) no se ejecutó por tiempo y costo. Sigue pendiente.

## 7. Destrucción y limpieza

| Paso | Resultado |
|---|---|
| Quitar protección contra borrado (apply local con `deletion_protection=false`, solo esos recursos) | 4 cambios (2 clústeres, base principal, bucket) |
| Réplica promovida `-d-dr` | Fuera del estado y borrada con `gcloud` (Terraform la habría recreado) |
| Clústeres de prod y de DR | 4 min 56 s cada uno, en paralelo |
| Usuario IAM de la base | No se pudo borrar por el `GRANT` de la tabla del simulacro: fuera del estado; se fue con la instancia |
| Base principal | 1 min 21 s |
| Red de prod | Destruida salvo los mismos 3 restos de PSA (Google los libera horas después de borrar Cloud SQL) |
| Variables | `TF_ROOTS` de vuelta a 5 raíces; borradas las 4 `PROD_*` |
| Código | PR #131 vuelve a apagar el clúster de DR y GitOps |

## 8. Hallazgos para el proceso

1. Autopilot puede dejar un nodo vivo con solo pods del sistema: "dev en 0
   réplicas" no garantiza 0 nodos ni libera el SSD. Para levantar prod hay que
   destruir el clúster de dev o quitar `workloads-dev` de `TF_ROOTS`.
2. Fusionar cualquier PR que dispare el Apply con `prod` en `TF_ROOTS` levanta
   prod con lo que haya en `main` (pasó con el #121).
3. Destruir prod pide tres pasos a mano: quitar la protección, sacar la réplica
   promovida del estado y sacar el usuario IAM si tiene objetos.
4. Las alertas de auditoría (CIS) y la de uso del owner mandaron correo durante
   el levantamiento: el canal de notificación funciona.
5. El clúster de DR no creó nodos hasta que llegó la carga del simulacro.

## Costo

ESTIMADO, no medido: unos 1 a 1.3 USD por hora con prod arriba; prod estuvo
arriba de las 23:32 del 25 nov a las 02:53 del 26 nov (unas 3 h 20 min), es
decir unos 3.5 a 4.5 USD, más minutos de Actions.
