# ADR 0002 — Cloud NAT en cada spoke, no en el hub

- **Estado:** aceptada. **Difiere del Diagrama 2**, que dibuja el Cloud NAT en el hub.
- **Fecha:** 2026-11-09

## Contexto

El Diagrama 2 pone Cloud NAT en el hub para dar salida a internet a todos los
entornos (flujo 2). Con la topología de peering del [ADR 0001](0001-peering-vs-ncc.md)
eso no funciona: **Cloud NAT solo traduce tráfico de las subredes de su propia
VPC**; no da servicio a VPC conectadas por peering. Las VMs de dev, qa y prod se
quedarían sin salida.

## Decisión

Cada spoke tiene su propio Cloud Router y Cloud NAT por región donde tenga
subredes:

- dev y qa: uno en us-central1;
- prod: uno en us-central1 y otro en us-east4 (DR).

Configuración: IPs de salida administradas por Google (`AUTO_ONLY`), todas las
subredes y rangos, y logging de errores. Las VMs siguen sin IP pública.

El Cloud Router del hub queda solo para la VPN (BGP); el del spoke solo
sostiene al NAT.

## Alternativas

| Opción | Por qué no |
|---|---|
| NAT en el hub (Diagrama 2) | No funciona con peering. |
| Proxy de salida o appliance en el hub con ruta por defecto exportada | Funciona, pero hay que operar VMs (alta disponibilidad, parches) y el peering no exporta la ruta 0.0.0.0/0 hacia internet sin un appliance. |
| Sin salida a internet | Rompe actualizaciones de paquetes e imágenes que no estén en Artifact Registry. |

## Consecuencias

- Cuatro gateways NAT en lugar de uno: más costo fijo, pero cada entorno tiene
  sus propias IPs de salida, lo que facilita listas blancas por entorno.
- El Diagrama 2 debe actualizarse para mostrar el NAT dentro de cada entorno.
