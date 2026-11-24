# ADR 0022 — Controles CIS que no se cierran

- **Estado:** aceptada por el equipo el 24 de noviembre de 2026, **sin respuesta de Banorte** (no se le preguntó). **Dos filas quedan abiertas:** la retención con Bucket Lock (control 2.3), que decide el dueño del proyecto, y los logs de DNS de la red de simulación (control 2.12), que nadie ha decidido.
- **Fecha:** 2026-11-24

## Contexto

`docs/cis/controles.md` compara 75 controles del CIS Google Cloud Platform
Foundation Benchmark v2.0.0 contra el código de Terraform.

- En `main` hay 18 controles en "no cumple".
- Cinco pull requests cierran 11 de ellos **en el código**: #88 (2.1), #89
  (2.4 a 2.11), #91 (3.8) y #92 (4.4). El #90 cierra una parte del 2.12.
- Al escribir este ADR esos pull requests están **abiertos, sin fusionar y sin
  aplicar en GCP**.
- Tras fusionarlos quedan **7 controles en "no cumple"**: 1.5, 1.6, 1.8, 2.2,
  2.3, 2.12 y 4.11.

Límites de todo lo que sigue:

- Es **análisis estático** del código. No se consultó el proyecto de GCP.
- **Security Command Center no se corrió**: exige organización y el sandbox
  no la tiene (ADR 0010 y ADR 0021).
- El PDF oficial del benchmark no se leyó. Los números se cotejaron contra la
  documentación de Security Command Center de Google.

Este ADR registra por qué no se cierra cada uno de los 7. Donde el repo no
dice el motivo, se escribe "sin motivo documentado".

## Decisión

Es una decisión **del equipo**, no de Banorte. Un control por fila.

| Control | Qué hay en el código | Qué se decide | Motivo |
|---|---|---|---|
| 1.5 Cuentas de servicio sin privilegios de administrador | La cuenta de apply del pipeline tiene 24 roles de proyecto, varios `*.admin` (`stages/0-bootstrap/variables.tf:120-148`, aplicados en `iam.tf:76-88`) | **No se cierra.** Riesgo aceptado | Una sola cuenta aplica todas las etapas y necesita crear llaves, redes, clústeres, bases y cuentas (ADR 0006; cada rol lleva su razón en un comentario de `variables.tf`). Mitigaciones: ver la tabla siguiente |
| 1.6 Sin Service Account User a nivel de proyecto | `roles/iam.serviceAccountUser` de proyecto para la cuenta de apply (`variables.tf:141`). Suprimido con `CKV_GCP_41` (`iam.tf:81`) | **No se cierra.** Riesgo aceptado | `5-workloads` crea las cuentas de la app y de los nodos, y GKE debe actuar como la de los nodos (comentario de `iam.tf:77-80`, ADR 0006). Darlo por cuenta y no por proyecto exigiría que las cuentas existan antes que el pipeline que las crea |
| 1.8 Separación de funciones en roles de cuentas de servicio | La misma cuenta tiene `iam.serviceAccountAdmin` e `iam.serviceAccountUser` (`variables.tf:140-141`). Suprimido con `CKV_GCP_49` (`iam.tf:82`) | **No se cierra.** Riesgo aceptado | El mismo que 1.6. ADR 0006: "la cuenta de apply podría actuar como cualquier cuenta del proyecto; lo mitiga que solo la usan los miembros del equipo desde `main`" |
| 2.2 Sink para todas las entradas de log | El sink `bnt-common-central-sink` tiene filtro (`stages/6-observability/main.tf:42-54`). Solo envía: logs de auditoría, logs de firewall, flow logs de las VPC y logs del recurso `k8s_cluster` | **No se cierra por ahora** | Por qué se eligió filtrar: **sin motivo documentado** (el ADR 0010 dice qué se envía, no por qué). Por qué no se quita ahora: el volumen sin filtro no está medido, y los PR #88 y #91 ya suben el volumen sin medirlo (lo dicen ellos mismos). Además falta el PDF: ver "Dudas" |
| 2.3 Retención con Bucket Lock en el bucket de logs | Ningún `retention_policy` ni `is_locked`. `modules/storage/main.tf:31-41` solo borra objetos a los `retention_days` (30 en el bucket de logs, ADR 0010) | **ABIERTO. Sin decidir.** Decide el dueño del proyecto | Es **irreversible**: un bucket con la política bloqueada no se puede borrar mientras tenga objetos retenidos, y la retención no se puede acortar ni quitar. Rompe `terraform destroy` del sandbox. No se escribe código hasta que haya decisión |
| 2.12 Logs de Cloud DNS en todas las VPC | Hub con política y logs (`modules/network-hub/main.tf:115-125`). Spokes con política en el PR #90. La red de simulación (`stages/3-networks/envs/shared/onprem-sim.tf:37`) no tiene | **Abierto. Sin decisión.** No se cerró en estos PR | **Sin motivo documentado.** El PR #90 lo dejó fuera de su alcance y lo dice. La red solo existe con `enable_onprem_simulation = true` (`false` por defecto). Cerrarlo es un recurso más; no es una excepción aceptada |
| 4.11 Confidential Computing | La única VM del código es el servidor LLM. No tiene `confidential_instance_config` (`modules/llm-server/main.tf`) | **No se cierra** | **Sin motivo documentado** de por qué no se eligió (el ADR 0015 no lo menciona). Lo que el repo respalda: la VM es un extra fuera del alcance, apagado por defecto (ADR 0015); usa `e2-standard-4` en dev y `e2-standard-8` por defecto (`stages/5-workloads/envs/dev/variables.tf:82-85`, `modules/llm-server/variables.tf:51-54`); la cuota `CPUS_ALL_REGIONS` del sandbox es 12 y un primer intento con 8 vCPU falló por cuota (ADR 0015). Lo demás, **sin verificar**: ver "Dudas" |

### Qué mitiga el riesgo de la cuenta de apply (1.5, 1.6 y 1.8)

Todo sale del ADR 0006 y del código de `stages/0-bootstrap`. Está escrito y
aplicado en el sandbox según `CLAUDE.md`; no se volvió a comprobar aquí.

| Mitigación | Dónde |
|---|---|
| La cuenta no tiene llaves. Se entra por Workload Identity Federation | `wif.tf`; control 1.4 |
| Solo la obtienen tokens de `main` disparados por los usuarios de `apply_actors` | `variables.tf:104-113`, ADR 0006 |
| Los pull requests usan otra cuenta, de solo lectura (`bnt-common-tf-plan`) | `iam.tf`, ADR 0006 |
| Una validación rechaza `owner`, `editor` y `viewer` | `variables.tf:150-153` |
| `resourcemanager.projectIamAdmin` va con condición de IAM: solo puede dar o quitar 7 roles | `iam.tf:131-158` |

Lo que **no** mitiga: "apply solo desde `main`" depende de proteger la rama
`main`, y el repo no tiene protección de rama (plan gratuito, ADR 0007). El
ADR 0006 lo deja como deuda manual.

### Los que necesitan organización

No están en "no cumple": están en "no aplica o no verificable en el sandbox".
Tampoco se pueden cerrar aquí. El motivo es el del ADR 0021: no hay
organización de GCP. Ese ADR no nombra estos controles uno por uno.

| Control | Por qué necesita organización |
|---|---|
| 1.3 Llaves de seguridad para administradores | Se configura en Cloud Identity o Workspace |
| 1.16 Contactos esenciales | Se definen en la organización. `1-org` no está desplegado |
| 2.14 Access Transparency | Se activa en la organización |
| 2.15 Access Approval | Se asume que depende de Access Transparency (**sin confirmar**) |
| 3.1 Sin red `default` | La red se borró a mano (ADR 0016). La política que evita que reaparezca (`compute.skipDefaultNetworkCreation`) va en `1-org` |
| 1.1 y 1.2 Credenciales corporativas y MFA | Sin organización no hay grupos ni dominio. Hay un rol `owner` dado a una persona |

Mismo límite para la medición: el objetivo 4 del reto se mide con Security
Command Center, que exige organización (ADR 0021, "Security Command Center sin
medir").

### Dudas que cambiarían una fila

| Control | Duda | Estado |
|---|---|---|
| 1.6 y 1.8 | El detector de Google habla de "un usuario" con esos roles. Aquí es una cuenta de servicio | Sin resolver. Hace falta el PDF |
| 2.2 | El detector de Google para 2.2 (`LOG_NOT_EXPORTED`) parece revisar otra cosa: según la documentación de Security Command Center, mira los campos `includeChildren` y `filter` del sink. No quedó claro si exige un sink sin filtro. Se leyó con una herramienta que resume la página, no el texto literal | **Sin resolver. Pendiente del PDF** |
| 4.11 | Que las máquinas `e2` no admitan Confidential VM, qué familias la admiten, su costo y si caben en la cuota | **Sin verificar.** Sale de memoria; el repo no lo documenta |
| 4.11 | Los nodos de GKE Autopilot no están en Terraform. La tabla no los evalúa | Sin evaluar |

## Alternativas

| Opción | Por qué no |
|---|---|
| Cambiar los roles `*.admin` de la cuenta de apply por roles propios más chicos (cierra 1.5) | Toca los 24 roles y todas las etapas, a nueve días de la entrega. Un permiso faltante solo se descubre al aplicar. `0-bootstrap` se aplica en local y es permanente |
| Una cuenta de apply por etapa (reduce 1.5, 1.6 y 1.8) | Más cuentas, más reglas de Workload Identity y un cambio en los cuatro workflows. No evaluado a fondo |
| Quitar el filtro del sink ya (cierra 2.2 según el título) | Volumen sin medir, y no se sabe si es lo que el control exige |
| Activar Bucket Lock ya (cierra 2.3) | Irreversible. No se toma sin el dueño del proyecto |
| Bucket Lock solo en producción, por variable apagada por defecto | Es una opción para el dueño. No está decidida ni escrita |
| Cambiar la VM del LLM a una máquina con Confidential Computing (cierra 4.11) | La VM es un extra apagado. El cambio no está verificado contra las cuotas ni contra GCP |
| Marcar estos controles como "no aplica" | No es cierto: aplican y el código no los cumple |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| 7 controles quedan en "no cumple" | 1.5, 1.6, 1.8, 2.2, 2.3, 2.12 y 4.11. Si Security Command Center se corriera, es de esperar que los marque. **Sin verificar**: no se corrió |
| 2.3 sigue abierto | Hasta que el dueño decida, los logs centrales se pueden borrar antes de sus 30 días por quien tenga permiso sobre el bucket |
| 2.12 sigue abierto | Si se enciende la simulación de la oficina, esa VPC no registra sus consultas DNS |
| El riesgo de la cuenta de apply sigue | Quien pueda empujar a `main` con un usuario de `apply_actors` obtiene una cuenta con roles de administración. Sin protección de rama (ADR 0007) |
| Lo cerrado solo está cerrado en el código | 2.1, 2.4 a 2.11, 3.8 y 4.4 dependen de fusionar los PR #88, #89, #91 y #92. El #88 además pide aplicar `0-bootstrap` en local. Las 8 alertas no se han probado provocando cada cambio |
| Numeración y títulos sin el PDF | Dos filas de este ADR (1.6 y 1.8, y 2.2) dependen de leer el texto oficial |
| Sin visto bueno de Banorte | Si Banorte exige cerrar alguno, este ADR se reemplaza |
