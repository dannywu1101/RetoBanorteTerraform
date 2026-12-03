# ADR 0020 — No se construye un módulo de MIG

**Actualización del 2 de diciembre de 2026.** La rama `codex/terraform-completion`
agrega [un MIG regional opcional](../../modules/compute-mig/README.md) para una
imagen endurecida. GKE conserva su función para la demo. El MIG se probó en
local con un proveedor simulado y sigue pendiente de desplegar en GCP.

- **Estado:** aceptada por el equipo el 23 de noviembre de 2026, sin respuesta de Banorte (ADR 0018). No hay código de MIG en el repositorio.
- **Fecha:** 2026-11-23

## Contexto

Un MIG (grupo de instancias administrado) es un conjunto de máquinas
virtuales iguales que Google crea, repara y escala a partir de una plantilla.

El diseño (sección 3.5, paso 4) dice: "Aplicación — GKE, MIG **o** Cloud
Run". El equipo lo lee como una alternativa, no como una suma: hace falta un
lugar donde corra la aplicación, no los tres.

Lo que ya hay para ese paso:

- **GKE Autopilot** (`modules/gke`, ADR 0009): desplegado en dev, con
  Binary Authorization (ADR 0011) y despliegue por el pipeline (ADR 0013).
- **Cloud Run** (`modules/cloud-run`): módulo en `main` con pruebas, sin
  aplicar. Cubre el caso de un contenedor sin clúster. Se conecta en dev
  (ADR 0018).

Las cuotas del sandbox son fijas: 12 vCPU y 250 GB de SSD. Ya frenaron la
primera prueba de GitOps (ADR 0014) y obligaron a achicar el servidor LLM
(ADR 0015).

## Decisión

**No se construye** un módulo de MIG. No hay módulo, ni pruebas, ni raíz que
lo llame.

El cómputo de aplicación del repositorio es GKE Autopilot, con Cloud Run como
segunda opción.

## Alternativas

| Opción | Por qué no |
|---|---|
| Construir el módulo y dejarlo sin desplegar, como Filestore (ADR 0019) | Sería código sin verificar en real y sin carga que lo use, a días de la entrega. Filestore se conserva porque ya estaba escrito; MIG no |
| Construirlo y desplegarlo en dev | Cada VM del grupo consume vCPU de la cuota de 12 y, con discos SSD, de los 250 GB. Compite con los nodos de Autopilot, que ya dejan poco margen |
| Sustituir GKE por un MIG | Se perdería lo ya probado: Binary Authorization, el despliegue por digest y GitOps para prod |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| Las cargas que exijan VM no tienen camino | Una aplicación que no pueda ir en contenedor no se puede desplegar con este repositorio |
| La única VM del repositorio no es un MIG | Es el servidor LLM de dev (`modules/llm-server`, ADR 0015): una instancia sola, sin plantilla, sin autoreparación ni escalado, y hoy apagada |
| No hay patrón de VM endurecida reutilizable | Lo que sí existe para una VM (sin IP pública, Shielded VM, disco con CMEK, cuenta propia sin llaves) vive dentro de `llm-server`, atado a ese uso |
| El paso 4 del diseño queda con dos de tres opciones | GKE desplegado y Cloud Run como módulo; MIG, nada |
| Sin visto bueno de Banorte | La lectura de "o" como alternativa es del equipo. Si Banorte exige MIG, esta ADR se reemplaza y hay que resolver antes la cuota |
