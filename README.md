# gcp-datacenter

Datacenter virtual en Google Cloud con Terraform para Banorte (Proyecto
Integrador, Tec de Monterrey).

## Estado

| Etapa | Estado |
|---|---|
| `0-bootstrap` | pendiente |
| `1-org` | pendiente |
| `2-security` | pendiente |
| `3-networks` | **código listo y probado; sin desplegar** — ver [AVANCE](docs/red/AVANCE.md) |
| `4-projects` | pendiente |
| `5-workloads` | pendiente |

## Estructura

```
modules/                  módulos reutilizables (sin estado propio)
  network-hub/  network-spoke/  firewall/  dns/  hybrid-connectivity/  cloud-armor/
stages/3-networks/envs/   raíces desplegables; se aplican en este orden:
  shared/ (hub)  ->  dev/  qa/  prod/
docs/red/                 plan de IPs, diagrama y avance
docs/adr/                 decisiones de arquitectura
scripts/verificar.sh      todas las verificaciones en local
```

## Verificar

```bash
./scripts/verificar.sh
```

Necesita Terraform `>= 1.9`, `tflint` y `checkov`. No usa GCP.
# RetoBanorteTerraform
