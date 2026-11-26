# Prueba del servidor LLM privado con token (dev, 26 nov 2026)

Extra fuera del alcance del reto (ADR 0015): servidor de modelos en dev con
Ollama detrás de nginx, que exige un token guardado en Secret Manager. Todo es
**MEDIDO** salvo donde dice lo contrario. Horas en UTC.

## Línea de tiempo

| Hora | Evento |
|---|---|
| 04:28:10 | Merge del PR #144 (`llm_server_enabled = true`) |
| 04:30:40 – 04:31:40 | Apply de `workloads-dev`: 12 recursos (VM en 18 s) |
| 04:34:55 | **Falla el arranque:** `nginx: [emerg] could not build map_hash, you should increase map_hash_bucket_size: 64` y `Script "startup-script" failed with error: exit status 1`. La línea `"Bearer <token>"` (55 caracteres) no cabe en el cubo de 64 bytes del `map` |
| 05:19:05 | Merge del PR #146 (`map_hash_bucket_size 128;`, reproducido y verificado antes en local con nginx 1.22) |
| (Apply) | 1 creado, 1 destruido: la VM se reemplazó porque cambió el script de arranque |
| 05:24:35 | Termina el script de arranque (modelo descargado): **5 min 30 s desde el merge** |
| 05:32:23 | Primera llamada de la prueba (no se intentó antes) |

## Resultados

| Prueba | Resultado |
|---|---|
| Sin token, desde un pod de dev | **401** |
| Token falso, desde un pod de dev | **401** |
| Puerto de Ollama directo (11435) desde un pod de dev | no alcanzable (`URLError`) |
| Con token, desde un pod de dev (`scripts/llm-explicar-plan.sh`, ejemplo de plan) | **responde** |
| Desde la Mac, fuera de la red de dev, al puerto 11434 | no alcanzable (timeout) |
| Velocidad (`llama3.2:3b`, `e2-standard-4`, sin GPU) | 5.4 tokens/s de respuesta (200 tokens), 19.1 tokens/s de entrada (437), carga del modelo 4.2 s, total 64 s |
| IP pública de la VM | ninguna |
| Shielded VM | arranque seguro, vTPM e integridad encendidos |
| Disco | CMEK con la llave `gke` del keyring de dev |
| Llaves de la cuenta `bnt-dev-llm` | 0 creadas por usuarios |
| Plan del CI con la VM encendida (PR #146, `plan (workloads-dev)`) | pasó: la cuenta de plan sí puede refrescar la versión del secreto (se temía que no, ADR 0015) |

Comandos de solo lectura usados: `gcloud compute instances describe`,
`gcloud compute disks describe`, `gcloud iam service-accounts keys list --managed-by=user`.

## Hallazgo sobre la calidad del modelo

En el ejemplo de plan, el modelo calificó como **riesgo bajo** una regla de
firewall que el ejemplo abre a internet. Un modelo de 3B parámetros, limitado
por la cuota de 12 vCPU y sin GPU, sirve para explicar en lenguaje llano, no
para decidir riesgos: la revisión humana y checkov/Conftest siguen mandando.

## Lo que no se midió

- Ruta con GPU (cuota de GPU en 0).
- Carga concurrente o varios usuarios.
- TLS: la llamada va por HTTP dentro de la red de dev.
- Rotación del token (requiere reemplazar el secreto y reiniciar la VM).

## Costo

ESTIMADO: ~0.13 USD por hora encendida (ADR 0015). Estuvo encendida de las
04:31 a la fusión del PR que la apaga (#147).

## Encendido desde apagado (ensayo de la demo, 26 nov 2026)

Medido por primera vez de punta a punta, con la VM apagada antes:

| Hora | Evento |
|---|---|
| 06:24:41 | Merge del PR #152 (`llm_server_enabled = true`) |
| 06:28:03 | VM en `RUNNING` |
| 06:28:33 | Termina el script de arranque: **3 min 52 s desde el merge** |
| 06:30:03 | Termina `scripts/llm-explicar-plan.sh --ejemplo checkov` (65 s; 150 tokens a 5.3 tokens/s; carga del modelo 8.8 s) |

La respuesta calificó bien el hallazgo de checkov (SSL no obligatorio en Cloud
SQL: riesgo alto). Apagado después con el PR #153.
