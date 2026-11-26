# Ensayo de las escenas del video (26 nov 2026)

Todo lo que va a salir en el video se corrió de principio a fin en dev el
26 nov 2026 entre las 07:20 y las 10:05 UTC, por el pipeline (PR que enciende,
PR que apaga). Al terminar, todo quedó como estaba: solo el clúster de dev, el
pod `demo` y Cloud SQL de dev. Prod y qa no se tocaron. La guía para grabar
(fuera del repositorio) se apoya en este documento.

Horas en UTC. `<proyecto>` y `<número>` sustituyen el ID y el número del
proyecto. Evidencias saneadas en [evidencia-2026-11-26/](evidencia-2026-11-26/).

## Resumen

| Escena | Resultado | Tiempo (MEDIDO) | Evidencia |
|---|---|---|---|
| `./scripts/verificar.sh` completo en `main` | Verde: fmt, validate, tflint 0, checkov 710/0/61 (724/0/61 con el código nuevo), conftest 24/24 | 139 s (con otros agentes corriendo); `lint` 14 s, `test` 46 s (523 bloques `run`) | — |
| CI en un PR (#157) | `verificar`, 5 planes comentados en el PR, 5 conftest y Infracost | 3 min 47 s (07:30:40 → 07:34:27). Infracost **se salta** (4 s): no existe el secreto `INFRACOST_API_KEY` | PR #157 |
| Política rechaza un bucket público (PR #156, cerrado sin fusionar) | Conftest `bucket_publico`: 2 FAIL (falta `public_access_prevention`, `allUsers`); checkov también en rojo | Conftest rojo **24 s** después de abrir el PR; `verificar` rojo a los 3 min 51 s | corridas 45775685513 (Políticas) y 45775685365 (CI) |
| Apply de un cambio en dev (#157) y segundo plan | 19 recursos creados; después Drift: 5 raíces "Sin drift" | Apply 5 min 48 s (merge 07:35:04 → 07:40:52; `workloads-dev` 4 min 24 s). Drift 28 s | Apply 45776411286; Drift 45777491487 |
| Drift con un cambio real | No se provocó (sería un cambio a mano). Ejemplo real: issue #7 "Drift detectado en workloads-dev" (22 nov) | — | issue #7 |
| Build | Construir, escanear (Trivy), firmar, desplegar por digest en dev, publicar paquete | 1 min 35 s (construir y firmar 49 s, desplegar 42 s, paquete 13 s) | corrida 45777631655 |
| Binary Authorization (dev en `DRYRUN`) | Imagen firmada: admitida sin veredicto. Imagen sin firma (`busybox` por digest): corre, pero queda en auditoría `denied by attestor … No attestations found` | Entradas de auditoría a ~1 min | [lectura-red-datos-observabilidad.txt](evidencia-2026-11-26/lectura-red-datos-observabilidad.txt), final |
| Red | 0 VMs con IP pública; 1 IP externa, la de Cloud NAT; peering hub↔dev `ACTIVE`, sin peering entre entornos; política de dev con deny desde 10.20/16 y 10.30/16 (prioridad 500) y deny-all al final; NAT `ALL_SUBNETWORKS_ALL_IP_RANGES` con logs | lectura | igual |
| Datos | Cloud SQL de dev: `ipv4Enabled: false`, solo IP privada, CMEK (llave `sql`), respaldos y PITR; todas las llaves simétricas con rotación `7776000s` (90 días); la de firma (asimétrica) sin rotación | lectura | igual |
| Fase 3 (#157 encender, #158 apagar) | Redis `PONG`/`SET`/`GET` con TLS y la contraseña **leída de Secret Manager por el pod** (Workload Identity); sin contraseña `NOAUTH`; contraseña falsa `WRONGPASS`; sin TLS conexión cortada. Cloud Run 200 con token / 403 sin token. Balanceador interno 200 / 403 | Script `scripts/prueba-fase3.sh`: 27 s. Encendido 07:40:51 → apagado 08:02:19 | [prueba-fase3.txt](evidencia-2026-11-26/prueba-fase3.txt) |
| Redis contra el plan del CI | **Arreglado**: el plan del CI del #158 y el Drift 45777491487 pasaron con Redis encendido (antes: `Error 403 … getAuthString`) | — | PR #158, Drift 45777491487 |
| Inventario de activos | **0 activos sin administrar** (1256 activos, 265 recursos en el estado); permisos por recurso 0; firewall 0; Kubernetes 1 (`app/app`, creada con `kubectl` por el script del LLM) | 113 s | [inventario-activos-dev.txt](evidencia-2026-11-26/inventario-activos-dev.txt) |
| Observabilidad | Tablero `bnt-datacenter`; 13 políticas de alerta habilitadas (4 de operación, 8 de auditoría CIS 2.4–2.11, uso del owner); sink central a un bucket con CMEK; auditoría de acceso a datos en todos los servicios | lectura | [lectura-red-datos-observabilidad.txt](evidencia-2026-11-26/lectura-red-datos-observabilidad.txt) |
| LLM (#165 encender, #166 apagar) | Sin token 401, token falso 401; `scripts/llm-explicar-plan.sh` respondió en español | Merge → arranque terminado **3 min 54 s**; script 102 s de reloj (79.6 s en Ollama, 300 tokens a 5.5 tokens/s) | [llm-explicar-plan.txt](evidencia-2026-11-26/llm-explicar-plan.txt) |
| Oficina simulada (#159 a #164) | IP privada sí; DNS por reenvío no | ver su runbook | [prueba-oficina-simulada-2026-11-26.md](prueba-oficina-simulada-2026-11-26.md) |
| `terraform plan` local de `3-networks/dev` | "No changes" | 7 s | — |

## Lo que salió mal y cómo quedó

| Qué | Causa | Estado |
|---|---|---|
| 5 pruebas de "apagado por defecto" en `5-workloads/dev` fallaban al encender la Fase 3 por defecto | No fijaban el valor | Arreglado en el #157 (valor explícito, como el LLM) |
| 2 pruebas de `shared` fallaban al encender la simulación por defecto | Igual | Arreglado en el #160 (bloque global con `enable_onprem_simulation = false`) |
| Balanceador interno: la primera llamada sin token, ~2 min después de crearlo, dio **503** en vez de 403 | El balanceador terminaba de propagarse (no investigado) | En la segunda corrida, 403 |
| El LLM explicó mal el plan de ejemplo | Dijo que el plan **desactivaba** PITR (lo activa) y calificó bajo el riesgo de la regla de firewall | Es un modelo de 3B sin GPU: sirve para explicar, no para decidir |
| La resolución DNS de la oficina simulada | La VPC simulada devuelve las respuestas por su propia ruta hacia 35.199.192.0/19 | No se arregla con una VPC de GCP; ver su runbook |

## Privacidad (lo que imprime datos del proyecto)

- `gh variable list` imprime el ID del proyecto dentro de `BINAUTHZ_ATTESTOR`, `BINAUTHZ_KEY_VERSION`, `CONFIG_REPOSITORY` e `IMAGE_REPOSITORY`.
- Los registros de los jobs de GitHub Actions muestran el bloque `env:` con `TF_VAR_hub_project_id`, `TF_VAR_project_id` y `TF_VAR_state_bucket` en claro (el número del proyecto va en el nombre del bucket).
- Los errores de `gcloud` imprimen la cuenta activa ("This command is authenticated as …").
- `kubectl get deploy -o wide` y la imagen del pod llevan el ID en la ruta de Artifact Registry.

## Costo de la noche (ESTIMADO)

Fase 3 ~21 min, oficina simulada ~52 min, LLM ~16 min, más el clúster y Cloud
SQL de dev que ya estaban encendidos: **menos de 1 USD** en total, sin contar
los minutos de GitHub Actions. No medido con la facturación.
