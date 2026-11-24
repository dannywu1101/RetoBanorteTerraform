# ADR 0021 — `1-org` y `4-projects` se entregan como código, sin desplegar

- **Estado:** aceptada por el equipo el 24 de noviembre de 2026, **sin respuesta de Banorte** (no se le preguntó). Al escribirla, el código todavía no está en `main`: se construye en pull requests aparte (ver "Estado al escribir"). Nada de esto se ha aplicado contra GCP.
- **Fecha:** 2026-11-24

## Contexto

El diseño (secciones 3.1 a 3.3 y 4 de `CLAUDE.md`) pide dos etapas que hoy no
existen en el repositorio:

| Etapa | Qué debería crear |
|---|---|
| `1-org` | Carpetas, grupos `gcp-*`, políticas de organización y logs centrales |
| `4-projects` | Los proyectos de servicio de cada entorno |

Las dos necesitan una **organización de GCP**. El proyecto corre en un sandbox
de **un solo proyecto**, sin organización (ADR 0004). Los pendientes 2, 3 y 4
de `CLAUDE.md` (permisos sobre la organización, su ID y los integrantes de los
grupos) siguen sin respuesta.

No se va a conseguir una organización ni a comprar un dominio antes de la
entrega del 3 de diciembre.

Sin organización tampoco se puede crear el perímetro de VPC Service Controls:
sus políticas cuelgan de la organización (ADR 0008).

La propuesta completa (recursos, variables y pruebas de cada pieza) la revisó
y aprobó el dueño del proyecto antes de escribir este ADR. Este documento
registra lo decidido, no repite el detalle de cada módulo.

## Decisión

Es una decisión **del equipo**, no de Banorte.

`1-org`, `4-projects` y los módulos `folder`, `iam`, `org-policies`, `project`
y `vpc-sc` se entregan como **código con pruebas**, así:

- Pruebas de `terraform test` con `mock_provider` (proveedor simulado) y
  `command = plan`, igual que el resto de los módulos.
- **Sin desplegar.** Ninguna de las dos raíces se aplica en el sandbox.
- **Fuera de `TF_ROOTS` y del pipeline.** Los workflows no tienen un job para
  estas raíces: ni plan, ni apply, ni drift.
- Lo que dependa de los pendientes 2, 3 y 4 queda como variable sin valor por
  defecto y con un TODO visible (`org_id`, `billing_account`, el dominio y los
  integrantes de los grupos, `cost_center`). No se inventa ningún valor.

Las cinco decisiones de diseño que quedaban abiertas, ya aprobadas por el
dueño del proyecto:

| # | Pregunta | Lo decidido |
|---|---|---|
| 1 | ¿Dónde viven el bucket de logs y su llave? | En `1-org`, con el proyecto `bnt-common-logs-01` y un keyring propio |
| 2 | ¿Terraform crea los grupos `gcp-*` o solo los referencia? | Los crea, con el interruptor `manage_groups` (apagado, solo los referencia) |
| 3 | ¿Desde dónde se llama `vpc-sc`? | Desde `4-projects` |
| 4 | ¿Los grupos de personas reciben roles de escritura? | Sí, solo donde lo dice la sección 3.2 de `CLAUDE.md` |
| 5 | ¿Solo las 4 políticas del diseño? | Se agregan tres: `sql.restrictPublicIp`, `storage.publicAccessPrevention` e `iam.disableServiceAccountKeyUpload`. Las pasa la raíz `1-org` |

Las 4 políticas del diseño son: sin IP pública en las VM, sin llaves de
cuentas de servicio, solo `us-central1` y `us-east4`, y sin red `default`.

## Desviaciones del diseño

Nueve puntos del diseño no se pueden construir como están escritos en
`CLAUDE.md`. Se avisan aquí en lugar de ajustar el diseño en silencio.

| # | Lo que dice el diseño | Por qué no se puede así | Qué se hace |
|---|---|---|---|
| 1 | "En prod, dos aprobaciones" figura entre las políticas de organización (3.3) | No es una política de organización. Es un control del pipeline | No va en `org-policies`. Lo cubre el workflow Apply (ADR 0007) |
| 2 | Las etapas se aplican en orden: `3-networks` antes que `4-projects` | Orden circular: la red necesita proyectos, y hoy nadie crea los proyectos host | Sin resolver. `4-projects` crea solo los proyectos de servicio y lee `3-networks` por estado remoto. Queda como deuda |
| 3 | VPC Service Controls va en `2-security` (sección 4) | El perímetro necesita el número del proyecto de prod, que sale de `4-projects` | `vpc-sc` se llama desde `4-projects` (decisión 3) |
| 4 | Los logs centrales van en `1-org`, y las llaves en `2-security` | El bucket de logs necesita un proyecto y una llave antes de que exista `2-security` | `1-org` crea `bnt-common-logs-01` y su llave (decisión 1). Por eso el módulo `project` se construye antes que `1-org` |
| 5 | Los permisos se dan a grupos, por carpeta (3.2) | Varios roles solo se pueden dar a nivel de organización, y alguien tiene que aplicar `1-org` la primera vez | Esos roles se dan en la organización. El primer apply lo hace una persona con permisos dados a mano (deuda) |
| 6 | Nombres `bnt-<carpeta>-<función>-<nn>` (sección 5) | La convención no cubre `bnt-common-net-hub`, que no lleva número. Y un ID como `bnt-prod-app-01` puede estar tomado en GCP | El módulo `project` acepta omitir el número. La disponibilidad de los ID no se puede comprobar sin aplicar |
| 7 | "Del paso 3 al 5 todo queda dentro del perímetro" (3.5) | VPC Service Controls protege las APIs de Google de los proyectos, no el tráfico del balanceador interno | El perímetro restringe las APIs de datos. El tráfico interno lo sigue controlando el firewall. La frase del diseño no es exacta |
| 8 | Solo `us-central1` y `us-east4` (3.3) | `gcp.resourceLocations` puede chocar con los buckets `_Default` de Cloud Logging, que son globales | **Sin confirmar.** Se entrega la política como está y el riesgo queda anotado |
| 9 | El entregable despliega el datacenter completo | Las pruebas simuladas comprueban la forma del plan, no que funcione en GCP | Se declara aquí y en cada pull request. No se presenta como verificado |

## Alternativas

| Opción | Por qué no |
|---|---|
| No escribir `1-org` ni `4-projects` | El diseño quedaría sin la jerarquía, los grupos, las políticas ni el perímetro. Con código y pruebas al menos se puede revisar qué se crearía |
| Conseguir una organización propia (dominio y Cloud Identity) | No da tiempo antes del 3 de diciembre y no sería la organización de Banorte |
| Meter las dos raíces en `TF_ROOTS` | El plan fallaría en cada corrida: no hay organización contra la cual planear |
| Simular carpetas y políticas dentro del proyecto sandbox | Las carpetas, los grupos y el perímetro no existen a nivel de proyecto. Lo probado no sería lo entregado |
| Esperar la respuesta de Banorte | No hay pregunta hecha ni fecha de respuesta |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| Nada de esto está verificado contra GCP | `mock_provider` comprueba la forma del plan: qué recursos salen y con qué argumentos. No comprueba que GCP los acepte. Este código puede fallar en su primer apply |
| Nombres sin confirmar | Los tipos de recurso y sus argumentos se comprobaron contra el esquema del proveedor instalado. Los nombres de constraints, roles y servicios salen de memoria y **no están confirmados contra GCP**; el proveedor simulado no los valida |
| El primer apply de `1-org` no puede ser del pipeline | Lo tendría que hacer una persona con permisos de organización dados a mano. La cuenta del pipeline también necesitaría roles de organización. Es una excepción a "nada a mano" que todavía no ocurre |
| Orden circular entre `3-networks` y `4-projects` | Desviación 2. No hay hoy quien cree los proyectos host de la red en modo landing zone |
| `gcp.resourceLocations` y los buckets `_Default` | Desviación 8. Sin confirmar si choca |
| VPC Service Controls no se puede probar | Exige organización. El perímetro de prod (3.5) queda solo como código, con `dry_run` por defecto |
| Security Command Center sin medir | El objetivo 4 del reto (CIS sin hallazgos críticos en Security Command Center) no se mide en el sandbox: el repo lo da por dependiente de la organización (ADR 0010). Lo que hay es checkov |
| Las políticas de organización no se aplican en el sandbox | Las reglas de 3.3 se cumplen hoy por el código de los módulos y por checkov, no por una prohibición heredada |
| Fuera del drift diario | Al no estar en el pipeline, nadie detecta cambios hechos a mano sobre estas raíces el día que se apliquen |
| checkov puede marcar hallazgos nuevos | Evaluará recursos que no había visto (`google_project`, permisos de organización). Cada pull request trae su resultado |
| Sin visto bueno de Banorte | Ni sobre entregar sin desplegar ni sobre las cinco decisiones. Si Banorte da acceso a su organización, esta ADR se reemplaza |

## Estado al escribir

Este ADR es el primer pull request de nueve. Los demás, uno por pieza:

1. Este ADR.
2. `modules/folder`
3. `modules/iam`
4. `modules/org-policies`
5. `modules/project`
6. `stages/1-org`
7. `modules/vpc-sc`
8. `stages/4-projects`
9. Documentación y el runbook "aplicar `1-org` cuando haya organización".

Al escribir esto, `main` no tiene ninguno de esos módulos ni esas raíces
(comprobado con `ls modules stages`). Cada pull request trae sus pruebas y el
resultado de `scripts/verificar.sh`; este ADR no da cifras.

Los pull requests de módulos tocan `modules/**`, que dispara el workflow
Apply al fusionarse. Como ninguna raíz del pipeline los llama, el plan
esperado de esas raíces es "No changes". **Sin verificar**: se comprueba en
cada fusión.
