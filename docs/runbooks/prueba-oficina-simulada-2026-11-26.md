# Prueba: una VM de dev alcanza la oficina simulada y resuelve su DNS (26 nov 2026)

> **Dev contra una oficina SIMULADA en GCP** (`bnt-sim-onprem-vpc`), no prod
> contra las oficinas de Banorte. Criterio del PDF: *"Una VM en prod alcanza un
> host on-premises por IP privada y resuelve su DNS"*.
>
> **Resultado: la mitad.** **IP privada: SÍ** (MEDIDO). **DNS por reenvío de
> Cloud DNS: NO** (MEDIDO; la causa está identificada con flow logs y es propia
> de simular la oficina con una VPC de GCP). Todo se encendió y se apagó por el
> pipeline; nada quedó encendido.

Horas en UTC. El ID y el número del proyecto se escriben `<proyecto>` y `<número>`.
Evidencia saneada: [evidencia-2026-11-26/oficina-simulada.txt](evidencia-2026-11-26/oficina-simulada.txt).

## 1. Qué se construyó

| Pieza | Dónde | Detalle |
|---|---|---|
| VPC de la oficina, HA VPN hub↔oficina con BGP | `stages/3-networks/envs/shared` (`onprem-sim.tf`, `vpn.tf`), interruptor `enable_onprem_simulation` | Ya existía como código; **primera vez aplicada** |
| DNS de la oficina `bnt-sim-onprem-dns` | `onprem-sim-hosts.tf` (PR #159), mismo interruptor | 192.168.0.53, zona `oficina.bnt.internal.`, servidor en Python de la imagen (la VPC simulada no tiene internet). Registra cada consulta con su origen en la consola serie (`DNS-OFICINA`) |
| Host de prueba `bnt-sim-onprem-host` | igual | 192.168.0.10, HTTP con un cuerpo fijo (`HOST-OFICINA`) |
| Reenvío del hub | `shared/main.tf` | Con la simulación encendida, el hub reenvía `oficina.bnt.internal.` a 192.168.0.53 (`forwarding_path = private`); dev lo consulta por una zona de peering DNS |
| Sonda `bnt-dev-app-onprem-probe` | `stages/5-workloads/envs/dev/onprem-probe.tf`, interruptor `onprem_probe_enabled` | Resuelve con el resolvedor normal de la VM (servidor de metadatos), hace ping, HTTP por nombre y una prueba negativa (NXDOMAIN). Reintenta 20 min y deja `PRUEBA-ONPREM` en la consola serie |

Las tres VMs: sin IP pública, Shielded VM (arranque seguro, vTPM, integridad),
disco `pd-standard` con CMEK, cuenta propia sin llaves. **Excepción de prueba:**
los discos de la oficina usan la llave `gke` de dev (2-security solo le da
permiso al agente de Compute Engine sobre esas llaves y no se aplicó).

## 2. Corridas

| Paso | PR | Corrida de Apply | Tiempo (MEDIDO) |
|---|---|---|---|
| Código, todo apagado | #159 | 45780855540 | 5 raíces "0 added, 0 changed, 0 destroyed" |
| Encender oficina y sonda | #160 | 45782446900 | merge 08:21:12 → fin 08:25:07: **3 min 55 s** (shared 28 recursos en 1 min 55 s; dev 1; workloads-dev 4) |
| Primer intento | — | — | sonda 08:25:26 → `RESULTADO=FALLA` 08:45:36 |
| Arreglo: el DNS responde con RA | #163 | 45786112379 | merge 08:47:08 → fin 08:49:56. Sonda reiniciada a las 08:50:03 (`gcloud compute instances reset`, sin cambio de configuración) |
| Segundo intento | — | — | sigue fallando el DNS (09:01) |
| Apagar | #164 | 45789614675 | merge 09:11:03 → fin 09:15:27; 33 recursos borrados |

Encendido en total: 08:23 a 09:15, unos 52 min. Costo ESTIMADO ~0.25 USD.

## 3. Lo que funcionó (MEDIDO)

- 4 túneles `ESTABLISHED`; las 2 sesiones BGP del hub `UP / Established`.
- El hub aprende `192.168.0.0/24` por los dos túneles; la oficina aprende `10.10.0.0/16` (dev), `10.0.0.0/24`, `10.0.1.0/24`, `10.20/16`, `10.30/16` y `35.199.192.0/19`.
- **IP privada:** la sonda (10.10.15.215, en dev) hace ping a 192.168.0.10 en cada intento. Los flow logs lo confirman: el ICMP sale de `bnt-dev-net-spoke-vpc` por `bnt-common-net-hub-tunnel-1` y entra a `bnt-sim-onprem-vpc` por `bnt-sim-onprem-tunnel-1`. Dev llega a la oficina **a través del hub y la HA VPN**, sin IP pública.
- **El reenvío de Cloud DNS sale:** el DNS de la oficina registra las consultas `host.oficina.bnt.internal` (A y AAAA) con origen en `35.199.192.0/19`, el rango de Cloud DNS. La zona de peering de dev y la de reenvío del hub están bien.

## 4. Lo que no funcionó: la respuesta del DNS no vuelve

La sonda nunca resolvió el nombre (`dns(resolvio='')`) y por eso el HTTP por
nombre también falló.

**Primer intento.** Con `dig` en local, la respuesta del servidor estaba bien
formada pero sin el bit RA ("recursion requested but not available"). Hipótesis:
Cloud DNS la descartaba. El PR #163 activó RA (con prueba). **No bastó.**

**Causa (MEDIDA con flow logs).** Las respuestas `192.168.0.53:53 → 35.199.x.x`
**sí salen** de la VM, pero los flow logs las registran **sin gateway**, mientras
el ICMP hacia dev sale por el túnel. Es decir, la VPC simulada no manda la
respuesta por la VPN: usa su propia ruta especial de retorno hacia
`35.199.192.0/19` (toda VPC de GCP la tiene para el reenvío de Cloud DNS, y no
aparece en la tabla de rutas), y la respuesta no regresa al hub que hizo la
consulta. La ruta aprendida por BGP hacia `35.199.192.0/19` no le gana.

**Conclusión.** Una oficina simulada **con una VPC de GCP no puede ser destino**
del reenvío de Cloud DNS. Contra una oficina real (fuera de GCP), las respuestas
vuelven por la VPN gracias a que el hub anuncia `35.199.192.0/19` por BGP, que es
lo que este código ya hace. **Eso no está probado.** No se consultó la
documentación de Google para confirmar el comportamiento: es lo que muestran los
flow logs.

Se detuvo a los dos intentos (regla de la sesión).

## 5. Qué falta para cerrar el criterio

| Opción | Qué demuestra | Costo / riesgo |
|---|---|---|
| Probar contra un DNS **fuera de GCP** (la oficina real con la ventana de Banorte, o un equipo con IPsec en otra nube o en un laboratorio) | El criterio tal como lo pide el PDF | Necesita la ventana con Banorte (pendiente 5 de `CLAUDE.md`) |
| Un reenviador DNS en el hub que consulte a 192.168.0.53 como cliente normal | Que dev resuelve el nombre de la oficina, pero **no** el reenvío directo de Cloud DNS | Una VM más; cambia la arquitectura de DNS: **no se hizo** |
| Hacerlo en prod | El criterio dice "VM en prod" | Prod no se levanta (decisión del dueño) |

No se probó: HTTP por IP (la sonda usa el nombre), TCP/53, una VM en prod, el
reenvío entrante (oficina → GCP).

## 6. Cómo repetirlo

1. PR que ponga `default = true` en `enable_onprem_simulation` (`stages/3-networks/envs/shared/vpn-variables.tf`) y en `onprem_probe_enabled` (`stages/5-workloads/envs/dev/variables.tf`). Cuota: 3 VMs `e2-micro` y 4 túneles; no encender junto con el LLM.
2. Tras el Apply (~4 min), leer la sonda:
   ```bash
   gcloud compute instances get-serial-port-output bnt-dev-app-onprem-probe --zone us-central1-a --project <proyecto> | grep -a PRUEBA-ONPREM
   ```
3. Ver lo que recibe la oficina: lo mismo con `bnt-sim-onprem-dns` y `grep -a DNS-OFICINA`.
4. Túneles y BGP: `gcloud compute vpn-tunnels list` y `gcloud compute routers get-status bnt-common-net-hub-vpn-cr --region us-central1`.
5. Apagar con otro PR que deje los dos en `false`.
