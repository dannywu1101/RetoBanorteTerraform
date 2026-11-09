# ADR 0004 — Dos modos de despliegue: sandbox y landing zone

- **Estado:** aceptada.
- **Fecha:** 2026-11-09

## Contexto

No sabemos si tendremos permisos sobre la organización de GCP de Banorte
(pendiente 2 de `CLAUDE.md`). Sin ellos no se pueden crear carpetas, aplicar
políticas jerárquicas de firewall ni, normalmente, crear varios proyectos. Aun
así el código tiene que poder probarse y demostrarse.

## Decisión

La etapa `3-networks` funciona en dos modos, elegidos con `mode` en
`envs/shared` y heredados por los spokes a través del estado remoto:

| | sandbox | landing_zone |
|---|---|---|
| Proyectos | Hub y spokes en **un solo proyecto** | Un proyecto por VPC (el hub es `bnt-common-net-hub`) |
| Shared VPC | Desactivada | Cada spoke es host (`google_compute_shared_vpc_host_project`) |
| Firewall | Política de red en cada VPC | Igual, o jerárquica por carpeta con `use_hierarchical_firewall = true` |
| Permisos | Owner del proyecto | Permisos de organización |

Los IDs de proyecto llegan por variables. **Esta etapa no crea proyectos**: eso
es trabajo de `4-projects` (o de `0-bootstrap` para el hub).

## Alternativas

| Opción | Por qué no |
|---|---|
| Solo landing zone | Sin permisos de org no se podría probar nada. |
| Dos bases de código distintas | Se desincronizan; lo que se prueba no sería lo que se entrega. |

## Consecuencias

- Mismo código y mismos módulos en los dos modos; cambiar de modo es cambiar
  variables, no reescribir.
- En sandbox, la Shared VPC y el firewall jerárquico **no se prueban contra GCP
  real**; solo con las pruebas simuladas (`terraform test`).
- Pasar de sandbox a landing zone recrea las VPC (cambian de proyecto): no es
  una migración en caliente.
