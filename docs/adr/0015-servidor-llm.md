# ADR 0015 — Servidor de modelos de lenguaje (LLM) privado en dev

- **Estado:** aceptada para dev; probada en el sandbox el 23 nov y **apagada** después (`llm_server_enabled = false`) para no gastar.
- **Actualización (26 nov 2026):** con token (PR #122, arreglo de nginx #146) se encendió y probó contra la VM real: 401 sin token y con token falso, responde con token a 5.4 tokens/s, listo 5 min 30 s tras el merge; apagado otra vez (PR #147). Ver `docs/runbooks/prueba-llm-token-2026-11-26.md`.
- **Fecha:** 2026-11-23

## Contexto

El equipo quiere un diferenciador fuera del alcance del reto: que la
plataforma pueda alojar un modelo de lenguaje **dentro** de la red del banco,
sin mandar datos a un servicio externo. Para un banco eso importa: lo que se
le pregunta al modelo nunca sale de su red.

Restricciones reales del sandbox:

- La cuota de GPU es **0** (`GPUS_ALL_REGIONS`, T4 y L4): hoy solo CPU.
- `CPUS_ALL_REGIONS` es **12** y el clúster de dev usa hasta 6: el primer
  intento, con 8 vCPU, falló por cuota. Caben 4.
- `SSD_TOTAL_GB` es 250 y los nodos del clúster usan 200: caben 30 GB.

## Decisión

Una VM de Compute Engine con **Ollama** sirviendo un modelo abierto chico,
creada por el módulo `llm-server` desde `5-workloads/dev`.

| Pieza | Detalle |
|---|---|
| VM `bnt-dev-app-llm` | En dev `e2-standard-4` (4 vCPU, 16 GB) por la cuota; el módulo trae `e2-standard-8` por defecto. Debian 12, sin IP pública, Shielded VM |
| Disco | 30 GB en dev (50 por defecto) cifrados con CMEK (llave `gke` de dev, que ya usa el agente de Compute Engine) |
| Cuenta `bnt-dev-llm` | Sin llaves; solo escribe logs y métricas. No lee datos |
| Instalación | Script de arranque: baja la versión **fijada** de Ollama, verifica su SHA-256 y solo entonces instala. Nunca `curl \| sh` |
| Modelo | `llama3.2:3b` por defecto (variable `llm_model`); se descarga por el Cloud NAT del spoke |
| Acceso | `http://<IP privada>:11434`, solo desde la red de dev. SSH solo por IAP con OS Login |
| Firewall | Ninguna regla nueva: la política de dev ya permite el tráfico interno e IAP, y niega qa y prod |
| Encendido y apagado | PR que cambia `llm_server_enabled` (por defecto `false`); el pipeline crea o borra la VM. Encendida tarda unos 5 min en contestar |
| `0-bootstrap` | La cuenta de apply gana `compute.instanceAdmin.v1` |

GPU: el módulo acepta `gpu_type` y `gpu_count`, valida que la máquina las
admita y cambia la política de mantenimiento. **No está probado con GPU**
(no hay cuota) y pide una imagen con controladores de NVIDIA (`boot_image`).

## Alternativas

| Opción | Por qué no (ahora) |
|---|---|
| Pod en GKE Autopilot | Reusaría Binary Authorization y el pipeline de imágenes, pero una imagen con el modelo pesa varios GB y cada nodo nuevo consume 100 GB de la cuota de SSD, que ya frenó la prueba de GitOps |
| Vertex AI (modelo administrado) | No hay nada que desplegar ni operar, pero el modelo no corre en nuestra red y pide VPC Service Controls para cerrarlo, que necesita organización |
| Esperar la cuota de GPU | Google puede tardar o negarla en proyectos nuevos; el módulo queda listo para cuando llegue |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| Lento | Medido el 23 nov desde un pod de dev: 6.5 tokens por segundo (una frase de 50 tokens en 15.7 s) con 4 vCPU. Sirve de demostración, no para carga real |
| La API no pide autenticación | Ollama no trae control de acceso. Cualquier carga de la red de dev puede usar el modelo. Para prod haría falta un proxy con identidad o un balanceador interno con IAP |
| Cuesta mientras existe | Con 4 vCPU, cerca de 0.13 USD por hora (unos 100 USD al mes encendida todo el tiempo) |
| Deja al clúster sin margen de cuota | Con la VM quedan 2 vCPU y 20 GB de SSD libres: Autopilot no puede agregar otro nodo en dev mientras exista |
| El modelo se baja de internet en cada VM nueva | Unos 2 GB desde el registro de Ollama. Para prod convendría guardarlo en un bucket propio con CMEK |
| La imagen base sigue la familia `debian-12` | No está fijada a una versión exacta; se actualiza al recrear la VM |
| Fuera del alcance de la Fase 3 | Es un extra. No sustituye a Memorystore, Filestore, ILB, MIG ni Cloud Run. Estado de esos cinco (actualizado el 25 nov 2026, según los ADR 0017 a 0020): `memorystore`, `cloud-run` e `internal-lb` construidos, aplicados y probados en dev el 23 nov y apagados después; `filestore` construido y nunca aplicado; MIG no se construye (ADR 0020) |

## Token de acceso (25 nov 2026)

Cierra la deuda "La API no pide autenticación" de la tabla anterior. Opción
aprobada por el equipo; **código y pruebas simuladas, la VM no se encendió**
(`llm_server_enabled` sigue en `false`).

| Pieza | Detalle |
|---|---|
| Ollama | Escucha solo en `127.0.0.1:11435`. Desde la red no se alcanza |
| nginx | En la misma VM, del repositorio de paquetes de Debian (`apt-get install nginx`). Atiende `11434` (el mismo puerto de antes, la salida `endpoint` no cambia) y responde `401` si falta `Authorization: Bearer <token>`. No reenvía el token a Ollama. Se quita el sitio por defecto (puerto 80) |
| Token | `random_password` de 48 letras y dígitos, generado por Terraform. Se guarda en el secreto `bnt-dev-llm-token` (una réplica en us-central1, CMEK con la llave `secrets` de dev, que ya usa el agente de Secret Manager) |
| Lectura en la VM | El script de arranque pide un token de acceso al servidor de metadatos y lee `versions/latest` por la API REST de Secret Manager. El token **no** va en los metadatos de la VM. Si no logra leerlo, nginx no se levanta |
| Permisos | `roles/secretmanager.secretAccessor` **solo sobre ese secreto** para la cuenta de la VM y la de la app de dev (`bnt-dev-app`). Ningún permiso nuevo a nivel de proyecto |
| Firewall | Dos reglas nuevas en la política de red de dev, solo para la cuenta de la VM: prioridad 1500 permite `tcp:11434` desde el rango de pods del clúster (`10.10.64.0/18`, leído del clúster); 1510 niega `tcp:11434` y `tcp:11435` desde `0.0.0.0/0`. Van antes de `allow-internal` (2000), así que el resto de la red de dev ya no entra al puerto. SSH por IAP (1000) no cambia |

Llamada desde un pod de dev con la cuenta de Kubernetes `app/app` (Workload
Identity como `bnt-dev-app`): primero se lee el token del LLM de Secret
Manager con el token de Google del pod, y luego se llama al LLM con el token
del LLM.

```bash
GTOKEN=$(curl -s -H 'Metadata-Flavor: Google' \
  http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token \
  | python3 -c 'import json,sys; print(json.load(sys.stdin)["access_token"])')
LLM_TOKEN=$(curl -s -H "Authorization: Bearer $GTOKEN" \
  "https://secretmanager.googleapis.com/v1/<salida llm_token_secret>/versions/latest:access" \
  | python3 -c 'import base64,json,sys; print(base64.b64decode(json.load(sys.stdin)["payload"]["data"]).decode())')
curl -s -H "Authorization: Bearer $LLM_TOKEN" http://<IP privada>:11434/api/generate \
  -d '{"model":"llama3.2:3b","prompt":"Hola","stream":false}'
```

Contras y deuda:

| Deuda | Motivo |
|---|---|
| El token queda en el estado de `5-workloads/dev` | `random_password` y la versión del secreto lo guardan en el estado, igual que la clave de la VPN (ADR 0005). Quien lea el bucket de estado lo ve |
| Rotarlo pide recrear | Cambiar el token es reemplazar `random_password` (p. ej. con `-replace`) y reiniciar la VM: la VM lo lee solo al arrancar |
| Posible fallo del plan con la VM encendida | La cuenta de plan tiene `secretmanager.viewer`, que no incluye `secretmanager.versions.access`. **Sin verificar** si el proveedor necesita ese permiso para refrescar la versión del secreto; si lo necesita, el plan del CI y el drift de `workloads-dev` fallarían mientras el servidor esté encendido, como pasa con Redis (ADR 0017). Apagado no hay nada que refrescar |
| Las IP de origen de los pods | La regla asume que el tráfico de los pods llega a la VM con la IP del pod (sin enmascarar), lo normal en GKE con rango alias. **Sin probar:** si se enmascarara con la IP del nodo, la regla bloquearía a todos los clientes |
| Rango de pods fijo al crear | Solo se abre el rango principal de pods del clúster. Si GKE agregara rangos adicionales de pods, sus pods no entrarían |
| Sin TLS | El token viaja en claro dentro de la red de dev (HTTP). Falta certificado interno |

## Caso de uso y deudas (25 nov 2026)

**Script escrito, no probado contra la nube:** la VM sigue apagada
(`llm_server_enabled = false`). Solo se revisó en local (`bash -n`,
shellcheck y la parte de Python contra un servidor simulado).

Caso de uso para enseñar a Banorte en unos 2 minutos: el modelo privado
explica en español un fragmento de `terraform plan` o un hallazgo de checkov,
y el texto nunca va a un servicio de IA externo.

| Pieza | Detalle |
|---|---|
| Script | `scripts/llm-explicar-plan.sh`, desde la Mac del operador con `kubectl` apuntando al clúster de dev (endpoint DNS) |
| Entrada | Ejemplos sintéticos e inventados en `scripts/llm-ejemplos/` (`plan.txt`: firewall abierto a internet, Cloud SQL con IP pública y sin PITR, bucket que se reemplaza; `checkov.txt`: `CKV_GCP_6`, Cloud SQL sin SSL obligatorio). `--archivo` acepta otro texto de hasta 8000 bytes |
| Pod | Temporal, en el espacio `app` con la cuenta `app/app` (Workload Identity como `bnt-dev-app`), con la copia **firmada** de python del simulacro (`app/drill/images.env`, por digest) y los mismos controles que `drill-traffic`. Se borra al terminar |
| Dentro del pod | Lee el token del LLM de Secret Manager con la identidad del pod y llama a `http://<IP privada>:11434/api/generate` con `Authorization: Bearer`. El texto llega por la entrada estándar; el token no sale del pod ni va en argumentos |
| Salida | La respuesta del modelo (en vivo) y sus métricas: tokens por segundo de respuesta (`eval_count` / `eval_duration`) y de entrada, carga del modelo y total |

Por dónde pasa el texto: Mac → API de GKE (endpoint DNS de Google, TLS e IAM;
el mismo canal de `kubectl`) → pod de dev → VM por IP privada. Lo que se
puede afirmar es que **no va a ningún servicio de IA de terceros** y que la
llamada al modelo no sale de la red de dev; no que "nada sale de la red": el
tramo hasta la API de GKE pasa por Google.

Deudas explícitas:

| Deuda | Motivo |
|---|---|
| Ruta con GPU no probada | La cuota de GPU del sandbox es 0. El módulo acepta `gpu_type` y `gpu_count`, pero nunca se encendió con GPU |
| Modelo pequeño | La cuota es de 12 vCPU en total: la VM de dev va con 4 y un modelo de 3B parámetros (~7 tokens por segundo). Sirve para demostrar, no para carga real |
| Margen de cuota del clúster | Con la VM encendida al clúster le quedan 2 vCPU y 20 GB de SSD libres (**dato del 23 nov 2026**, no vuelto a medir). El pod temporal puede quedarse `Pending` si hace falta un nodo nuevo |
| HTTP sin TLS dentro de dev | La API va por HTTP: el token y el texto viajan en claro dentro de la red de dev. Falta un certificado interno |
| Rotar el token implica reemplazar y reiniciar | Reemplazar `random_password` y reiniciar la VM, que solo lee el token al arrancar (ver "Token de acceso") |
| Posible fallo del plan del CI con el LLM encendido | Si la cuenta de plan no puede leer la versión del secreto (`secretmanager.versions.access`), el plan del CI y el drift de `workloads-dev` fallarían mientras el servidor exista. **Sin verificar** |
