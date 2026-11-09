# ADR 0003 — Rangos reservados para GKE, balanceadores internos y PSA

- **Estado:** propuesta; pendiente de validar con Guillermo (redes) y con Banorte.
- **Fecha:** 2026-11-09

## Contexto

El Diagrama 2 solo define una subred `/20` por entorno (más la DR de prod).
Los sprints 6 y 7 necesitan más espacio:

- **GKE** usa rangos secundarios de la subred para pods y services. Agregarlos
  después a una subred con cargas es posible, pero cambiarlos obliga a recrear
  el clúster.
- **Balanceadores internos L7** exigen una subred proxy-only por región.
- **Cloud SQL, Memorystore y Filestore** con IP privada necesitan un rango
  reservado para Private Service Access, que no se puede achicar después.

## Decisión

Cada entorno es dueño de su `/16` completo (`10.10`, `10.20`, `10.30`) y se
reservan desde ahora:

| Uso | Tamaño | Por qué ese tamaño |
|---|---|---|
| Pods de GKE | `/18` (16 384 IPs) | ~64 nodos con 110 pods cada uno, con margen |
| Services de GKE | `/20` (4 096 IPs) | Holgado para servicios internos |
| Proxy-only | `/23` | Tamaño mínimo recomendado por Google |
| PSA | `/20` | Varias instancias de Cloud SQL y Memorystore |
| Subred us-east4 | `/20` | Reservada en dev y qa; creada en prod (DR) |

La tabla completa está en [plan-ip.md](../red/plan-ip.md).

## Alternativas

| Opción | Por qué no |
|---|---|
| Esperar a los sprints 6 y 7 | Habría que rehacer subredes con cargas encima. |
| GKE con rangos de otra parte de `10.0.0.0/8` | Rompe la regla "un /16 por entorno" que usan el firewall y los anuncios BGP. |

## Consecuencias

- Cada entorno anuncia un solo prefijo a la oficina y el firewall lo niega con
  una sola regla.
- Banorte debe confirmar que `10.10/16`, `10.20/16` y `10.30/16` no se usan en
  su red (hoy solo sabemos de `192.168.0.0/16`).
- **Pendiente:** no hay rangos de GKE reservados para la DR de prod en us-east4.
