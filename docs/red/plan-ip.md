# Plan de direccionamiento IP

> **Estado:** propuesta del equipo, **pendiente de confirmar** con Guillermo
> (redes) y con el área de redes de Banorte. Los rangos marcados con † vienen
> del Diagrama 2; el resto son reservas nuevas (ver
> [ADR 0003](../adr/0003-rangos-reservados.md)).

## Criterios

- Todo es RFC1918 y vive en `10.0.0.0/8`, para no cruzarse con la red de
  oficinas `192.168.0.0/16`.
- Cada entorno es dueño de un `/16` completo. Así el firewall niega un entorno
  con una sola regla y el hub anuncia un solo prefijo por entorno a la oficina.
- Los rangos de GKE y de Private Service Access se reservan desde ahora, aunque
  se usen hasta los sprints 6 y 7, porque agregar rangos secundarios a una
  subred con cargas obliga a recrearlas.

## Bloques por entorno

| Bloque | Dueño | Uso |
|---|---|---|
| `10.0.0.0/16` † | hub (`bnt-common-net-hub`) | Conectividad: VPN, DNS |
| `10.10.0.0/16` | dev | Spoke de desarrollo |
| `10.20.0.0/16` | qa | Spoke de pruebas |
| `10.30.0.0/16` | prod | Spoke de producción y su DR |
| `192.168.0.0/16` † | Banorte | Oficinas y datacenter (o la VPC simulada) |

## Detalle

| Uso | hub | dev | qa | prod |
|---|---|---|---|---|
| Subred us-central1 | `10.0.0.0/24` | `10.10.0.0/20` † | `10.20.0.0/20` † | `10.30.0.0/20` † |
| Subred us-east4 | `10.0.1.0/24` | reservado `10.10.16.0/20` | reservado `10.20.16.0/20` | `10.30.16.0/20` † (DR, se crea) |
| Proxy-only us-central1 (ILB L7) | – | `10.10.32.0/23` | `10.20.32.0/23` | `10.30.32.0/23` |
| Proxy-only us-east4 | – | – | – | `10.30.34.0/23` |
| GKE pods (secundario de la subred us-central1) | – | `10.10.64.0/18` | `10.20.64.0/18` | `10.30.64.0/18` |
| GKE services (secundario) | – | `10.10.128.0/20` | `10.20.128.0/20` | `10.30.128.0/20` |
| Private Service Access (Cloud SQL, Memorystore, Filestore) | – | `10.10.240.0/20` | `10.20.240.0/20` | `10.30.240.0/20` |

Nombres de los rangos secundarios (los usará el módulo de GKE): `gke-pods` y
`gke-services`.

## Conectividad híbrida

| Elemento | Valor |
|---|---|
| ASN del Cloud Router del hub | `64514` |
| ASN on-prem | `65001` (**placeholder**, lo define Banorte) |
| Túnel 0 (link-local) | `169.254.0.0/30` — hub `.1`, oficina `.2` |
| Túnel 1 (link-local) | `169.254.1.0/30` — hub `.1`, oficina `.2` |
| Subred de la VPC simulada | `192.168.0.0/24` (DNS simulado previsto en `192.168.0.53`) |

## Rangos de Google que aparecen en el código

| Rango | Para qué |
|---|---|
| `35.235.240.0/20` | Origen de los túneles de IAP (SSH/RDP administrativo) |
| `35.191.0.0/16`, `130.211.0.0/22` | Sondas de salud de los balanceadores |
| `35.199.192.0/19` | Origen de las consultas de Cloud DNS hacia la oficina; el hub lo anuncia por BGP |
| `199.36.153.4/30` | `restricted.googleapis.com` (por defecto, compatible con VPC-SC) |
| `199.36.153.8/30` | `private.googleapis.com` (alternativa) |

## Espacio libre dentro de cada /16

Quedan sin asignar `x.x.144.0` – `x.x.239.255` en los tres entornos, más
`x.x.34.0` – `x.x.63.255` en dev y qa y `x.x.36.0` – `x.x.63.255` en prod.
**Pendiente:** los rangos de GKE para la DR
de prod en us-east4 no están reservados; hay que elegirlos de ese espacio libre
antes del simulacro de DR.

## Cómo se valida

El código rechaza un plan si:

- algún rango no es RFC1918 (validación de variables);
- algún rango de un entorno se solapa con el hub, con on-prem, con otro entorno
  o con otro rango del mismo entorno (precondición en la VPC, ver
  `modules/network-spoke/cidr.tf`).

Hay pruebas que lo comprueban, por ejemplo `falla_si_se_solapa_con_onprem` en
`modules/network-spoke/tests/`.
