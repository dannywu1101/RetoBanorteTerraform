# ADR 0015 — Servidor de modelos de lenguaje (LLM) privado en dev

- **Estado:** aceptada para dev; probada en el sandbox el 23 nov y **apagada** después (`llm_server_enabled = false`) para no gastar.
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
