# Avance de la red en Terraform — etapa `3-networks`

**Equipo:** Marcelo Cárdenas, Fernando Rentería, Guillermo Montemayor, Danny Wu
**Socio formador:** Banorte · **Fecha del corte:** 9 de noviembre de 2026

## Resumen

La red del Diagrama 2 ya está escrita como código. Todo el código pasa las
verificaciones de formato, validación, pruebas automáticas, `tflint` y
`checkov`. **Todavía no se ha desplegado en GCP**: no hay credenciales ni
proyecto asignado, así que las pruebas usan un proveedor simulado (ver
[Evidencia](#evidencia)).

| | |
|---|---|
| Módulos reutilizables | 6 (`network-hub`, `network-spoke`, `firewall`, `dns`, `hybrid-connectivity`, `cloud-armor`) |
| Raíces desplegables | 4 (`shared` = hub, `dev`, `qa`, `prod`) |
| Pruebas automáticas | 85, todas en verde |
| Hallazgos de `tflint` / `checkov` | 0 / 0 (1 supresión justificada: falso positivo de checkov, ver `modules/cloud-armor/main.tf`) |
| Decisiones documentadas | 5 ADR en [`docs/adr/`](../adr/README.md) |

Documentos relacionados: [plan de IPs](plan-ip.md) ·
[diagrama Mermaid](diagrama-red.md) · [ADRs](../adr/README.md).

## Del Diagrama 2 al código

| Caja del Diagrama 2 | Módulo | Recursos principales | Dónde se instancia |
|---|---|---|---|
| Hub `bnt-common-net-hub` · 10.0.0.0/16 | `network-hub` | `google_compute_network`, `google_compute_subnetwork` (×2) | `envs/shared` |
| Cloud Router (aprende rutas de la oficina) | `network-hub` | `google_compute_router` (ASN 64514) | `envs/shared` |
| HA VPN · 2 túneles · BGP · SLA 99.99 % | `hybrid-connectivity` | `google_compute_ha_vpn_gateway`, `google_compute_vpn_tunnel` (×2), `google_compute_router_interface` (×2), `google_compute_router_peer` (×2) | `envs/shared` |
| Cloud DNS: reenvío a la oficina | `network-hub` | `google_dns_managed_zone` (forwarding), `google_dns_policy` (inbound) | `envs/shared` |
| Entornos dev / qa / prod | `network-spoke` | `google_compute_network`, subredes con rangos de GKE, subredes proxy-only | `envs/dev`, `envs/qa`, `envs/prod` |
| prod DR en us-east4 · 10.30.16.0/20 | `network-spoke` | 2.ª subred, 2.ª proxy-only, 2.º Cloud NAT | `envs/prod` |
| Conexión hub ↔ entornos | `network-spoke` | `google_compute_network_peering` (×2 por spoke) | cada spoke |
| Cloud NAT (solo salida) | `network-spoke` | `google_compute_router` + `google_compute_router_nat` por región | cada spoke ([ADR 0002](../adr/0002-nat-por-spoke.md)) |
| Cloud DNS: zona privada por entorno | `dns` | `google_dns_managed_zone` (`<env>.gcp.bnt.internal.`), zona `googleapis.com.`, zona de peering | cada spoke |
| Firewall deny-all | `firewall` | `google_compute_network_firewall_policy` + reglas (o política jerárquica) | las 4 raíces |
| Admins por IAP (Diagrama 3) | `firewall` | regla `allow-iap-admin` (35.235.240.0/20 → tcp 22/3389) | las 4 raíces |
| Datos solo con IP privada (Diagrama 3) | `network-spoke` | `google_compute_global_address` + `google_service_networking_connection` | cada spoke |
| "dev, qa y prod no se hablan" | `network-spoke` + `firewall` | peering no transitivo + regla `deny-other-envs` | cada spoke |
| Oficina (para pruebas) | — | VPC `bnt-sim-onprem-vpc` + 2.º lado de la VPN | `envs/shared` (opcional) |
| Cloud Armor (WAF OWASP, Log4j, rate limiting) | `cloud-armor` | `google_compute_security_policy` | Módulo listo; se conecta al balanceador global en el sprint 6 |

## Qué está terminado

- [x] Hub, tres spokes y la DR de prod, con el plan de IPs del equipo.
- [x] Peering hub ↔ spoke con los flags pedidos (hub exporta, spoke importa) y `routing_mode = GLOBAL`.
- [x] Private Google Access y flow logs con muestreo completo (1.0, control CIS 3.8; antes 0.5) y todos los metadatos en todas las subredes. Las subredes proxy-only no admiten flow logs.
- [x] Cloud NAT por spoke y por región; ninguna VM ni base de datos con IP pública.
- [x] Rangos reservados para GKE, balanceadores internos y Private Service Access.
- [x] Firewall deny-all con IAP, health checks, tráfico interno, on-prem por puertos y negación explícita de los otros entornos. Logging en todas las reglas.
- [x] DNS: zona privada por entorno, APIs de Google por `restricted.googleapis.com`, reenvío y peering DNS hacia la oficina.
- [x] HA VPN con 2 túneles y BGP; el hub anuncia sus subredes, los /16 de los spokes y `35.199.192.0/19` (Cloud DNS).
- [x] Simulación de la oficina para probar la VPN sin el circuito real.
- [x] Modos `sandbox` (un proyecto) y `landing_zone` (un proyecto por VPC, Shared VPC, firewall jerárquico opcional).
- [x] Validaciones: CIDR RFC1918, regiones permitidas, etiquetas obligatorias, ASN privados y **no solapamiento** con `192.168.0.0/16`.
- [x] Política de Cloud Armor: OWASP `sqli` y `xss`, Log4Shell siempre bloqueado, límite de 100 peticiones/min por IP, modo preview para afinar.
- [x] Salidas para `4-projects` y `5-workloads`: IDs y self-links de subredes, nombres de rangos secundarios, conexión PSA, zonas DNS y política de firewall.

## Qué está pendiente

| Pendiente | Responsable | Bloquea |
|---|---|---|
| Etapa `0-bootstrap` (bucket de estado remoto). Mientras tanto se usa backend local. | Equipo | Migrar a `backend.tf.example` |
| `terraform plan` y `apply` contra GCP real | Equipo | Proyecto sandbox y credenciales |
| Servidor DNS en `192.168.0.53` y host de prueba en la VPC simulada. **Aplicados y probados el 26 nov 2026 y apagados** ([prueba-oficina-simulada-2026-11-26.md](../runbooks/prueba-oficina-simulada-2026-11-26.md)): la sonda de dev alcanza el host por IP privada a través de la HA VPN; **la resolución DNS por reenvío no funciona contra una oficina simulada en GCP** (la VPC simulada devuelve las respuestas por su propia ruta especial hacia 35.199.192.0/19, no por la VPN). Falta probar el DNS contra un servidor fuera de GCP | Equipo | Criterio "una VM en prod alcanza on-prem y resuelve su DNS" |
| Rangos de GKE para la DR de prod en us-east4 | Equipo (Guillermo) | Simulacro de DR |
| ~~Decidir cómo proteger la clave de la VPN en el estado~~ Decidido el 25 nov 2026: opción 1 con deuda | Danny (seguridad) | [ADR 0005](../adr/0005-secreto-vpn-en-estado.md), sección "Cierre" |
| Confirmar si el reenvío DNS entrante del hub necesita regla de firewall para el puerto 53 | Equipo | Pruebas de DNS desde la oficina |
| Valor real de `cost_center` | Equipo | Etiquetas |
| Conectar `cloud-armor` al balanceador global y crear el certificado TLS | Equipo | Sprint 6 (cuando haya backends) |
| Perímetro de VPC Service Controls de prod | Danny (seguridad) | Etapa `2-security` |

## Qué depende de Banorte

Todos estos valores están como **placeholders** marcados `TODO(Banorte)` en los
`terraform.tfvars.example`. No se inventó ningún dato de Banorte.

| Dato | Placeholder actual |
|---|---|
| Confirmar el plan de IPs (`10.0/16`, `10.10/16`, `10.20/16`, `10.30/16`) | propuesta del equipo |
| Bloques reales de oficinas y datacenter | `192.168.0.0/16` |
| IPs públicas del equipo VPN de la oficina | `203.0.113.10`, `203.0.113.11` (rango de documentación) |
| ASN BGP de la oficina | `65001` |
| Dominio DNS interno | `banorte.onprem.` |
| IPs de los servidores DNS de la oficina | `192.168.0.53` |
| Permisos sobre la organización de GCP (Shared VPC, firewall jerárquico) | se trabaja en modo `sandbox` |
| Ventana para probar la VPN contra las oficinas | — |
| ¿Hay requisito de residencia de datos? Cambiaría las regiones a `northamerica-south1` | se usan us-central1 y us-east4 |

## Desviaciones respecto al diseño original

| Diseño original | Lo que hace el código | Por qué |
|---|---|---|
| Una sola Shared VPC con subredes por entorno (Diagrama 2) | Hub-and-spoke con peering | Aislamiento real entre entornos ([ADR 0001](../adr/0001-peering-vs-ncc.md)) |
| Cloud NAT en el hub | Cloud NAT en cada spoke | El NAT no sirve a VPC por peering ([ADR 0002](../adr/0002-nat-por-spoke.md)) |
| Nada de secretos en el estado | La clave de la VPN queda en el estado | Limitación del proveedor `google` 6.x ([ADR 0005](../adr/0005-secreto-vpn-en-estado.md)) |
| Solo proveedores `google` y `google-beta` | Se agregó `random` (solo en `envs/shared`) | Generar la clave de la VPN simulada. `google-beta` no se declaró porque ningún recurso lo usa. |
| — | Limitación: la oficina no alcanza Cloud SQL / Memorystore por IP privada | El peering no es transitivo ([ADR 0001](../adr/0001-peering-vs-ncc.md)) |

## Cómo reproducirlo

Requisitos: Terraform `>= 1.9`, `tflint` y `checkov`. No hace falta cuenta de GCP
para verificar.

```bash
cd gcp-datacenter
./scripts/verificar.sh          # formato, validate, pruebas, tflint, checkov
./scripts/verificar.sh test     # solo las pruebas
```

Para ver el plan simulado de un entorno (qué recursos se crearían y con qué
valores):

```bash
cd stages/3-networks/envs/prod
terraform init -backend=false
terraform test -verbose
```

Para desplegar: `shared` y `dev` ya se desplegaron a mano en el proyecto
sandbox (12 y 20 recursos). Desde ahora el despliegue lo hace el pipeline de
GitHub Actions; el estado vive en el bucket de 0-bootstrap. Para correrlo en
local:

```bash
gcloud auth application-default login
cd stages/3-networks/envs/shared
cp terraform.tfvars.example terraform.tfvars   # llenar hub_project_id y cost_center
terraform init -backend-config="bucket=<salida state_bucket de 0-bootstrap>"
terraform plan
# después, en el mismo orden: envs/dev, envs/qa, envs/prod
```

Pasar del estado local al bucket y encender el pipeline:
[docs/runbooks/migrar-estado.md](../runbooks/migrar-estado.md).

El orden importa: los spokes leen el estado de `envs/shared` para hacer el
peering y validar que sus rangos no se solapen.

## Evidencia

Salida de `./scripts/verificar.sh` del 9 de noviembre de 2026 (sección de pruebas y
análisis estático):

```text
== terraform test
  OK    modules/cloud-armor  Success! 10 passed, 0 failed.
  OK    modules/dns  Success! 8 passed, 0 failed.
  OK    modules/firewall  Success! 11 passed, 0 failed.
  OK    modules/hybrid-connectivity  Success! 12 passed, 0 failed.
  OK    modules/network-hub  Success! 10 passed, 0 failed.
  OK    modules/network-spoke  Success! 14 passed, 0 failed.
  OK    stages/3-networks/envs/dev  Success! 5 passed, 0 failed.
  OK    stages/3-networks/envs/prod  Success! 5 passed, 0 failed.
  OK    stages/3-networks/envs/qa  Success! 5 passed, 0 failed.
  OK    stages/3-networks/envs/shared  Success! 5 passed, 0 failed.
== tflint
  OK    0 hallazgos
== checkov
  OK    Passed checks: 25, Failed checks: 0, Skipped checks: 1

Todo en verde.
```

Recursos que crearía cada raíz, según el plan simulado:

| Raíz | Recursos |
|---|---|
| `shared` (sin VPN) | 12 |
| `shared` con la simulación de la oficina | 33 |
| `dev` | 20 |
| `qa` | 20 |
| `prod` (con DR) | 24 |

**`terraform plan` contra GCP:** no disponible. Falta un proyecto sandbox y
credenciales. Los conteos de arriba salen del plan simulado de las pruebas, no
de GCP.

### Qué comprueban las pruebas

- Todas las subredes tienen Private Google Access y flow logs al 1.0 por defecto (se pueden bajar hasta 0.5, no menos).
- Existe la regla deny-all y es la de prioridad más baja; el deny entre entornos se evalúa antes que cualquier allow.
- Existe un Cloud NAT por cada región de cada spoke.
- El peering tiene los flags correctos en cada lado.
- Un rango que se solapa con `192.168.0.0/16`, con el hub o con otro entorno hace fallar el plan.
- La VPN tiene 2 túneles, IPs BGP complementarias en los dos lados y anuncia los spokes y `35.199.192.0/19`.
- Cloud Armor bloquea sqli, xss y Log4j (este último nunca en preview) y limita las peticiones por IP con respuesta 429.
- La VPN real exige leer la clave de Secret Manager; no se pueden activar la simulación y la VPN real a la vez.
