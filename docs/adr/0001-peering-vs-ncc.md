# ADR 0001 — Hub-and-spoke con VPC Network Peering

- **Estado:** aceptada por el equipo; pendiente de validar con Banorte.
- **Fecha:** 2026-11-09

## Contexto

El documento de las Fases 1 y 2 dice "topología hub-and-spoke", pero el
Diagrama 2 dibuja dev, qa y prod como subredes de una sola Shared VPC
separadas por firewall. Son modelos distintos y había que elegir uno.

Requisitos que pesan:

- dev, qa y prod **no deben comunicarse** entre sí;
- todos los entornos deben llegar a la oficina por la HA VPN del hub;
- prod quedará dentro de un perímetro de VPC Service Controls.

## Decisión

Una VPC por entorno (spoke) y una VPC de conectividad (hub), unidas con
**VPC Network Peering**:

- lado hub: `export_custom_routes = true` (exporta lo que aprende por BGP);
- lado spoke: `import_custom_routes = true` (así aprende la ruta a la oficina);
- el Cloud Router del hub anuncia a la oficina, en modo CUSTOM, sus subredes y
  los /16 de cada spoke;
- `routing_mode = "GLOBAL"` en todas las VPC.

Como el peering **no es transitivo**, dev no tiene ruta a qa ni a prod aunque
los tres estén conectados al hub. Además, cada firewall niega los /16 de los
otros entornos (defensa en profundidad).

## Alternativas

| Opción | Por qué no |
|---|---|
| Shared VPC única con subredes por entorno (Diagrama 2 literal) | El aislamiento depende solo del firewall: una regla mal escrita conecta prod con dev. También complica un perímetro de VPC-SC solo para prod. |
| Network Connectivity Center (NCC) con spokes VPC | Sí resuelve la transitividad hacia la oficina (ver abajo), pero agrega costo y complejidad, y el equipo no tiene experiencia con él. Queda como evolución. |
| Una VPN por entorno | Triplica túneles, sesiones BGP y costo. |

## Consecuencias

- **Limitación conocida:** la oficina no alcanza los servicios con Private
  Service Access (Cloud SQL, Memorystore, Filestore). El camino oficina → hub →
  spoke → red de servicios de Google son dos saltos de peering, y el peering no
  es transitivo. Las aplicaciones del propio spoke sí llegan a sus datos. Si
  Banorte necesita acceso directo desde la oficina a Cloud SQL, la salida es
  NCC o un proxy en el spoke.
- Límite de GCP: una VPC admite hasta 25 peerings; con 3 spokes hay holgura.
- En modo landing zone, cada spoke es a la vez host de Shared VPC para los
  proyectos de aplicación de su entorno (etapa 4-projects).
- Este ADR **contradice** la sección 7 de `CLAUDE.md` ("el código debe seguir el
  diagrama, una sola Shared VPC"). El equipo eligió peering; `CLAUDE.md` se
  actualiza para reflejarlo.
