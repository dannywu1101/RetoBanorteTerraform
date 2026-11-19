# gcp-datacenter

Datacenter virtual en Google Cloud con Terraform para Banorte (Proyecto
Integrador, Tec de Monterrey).

## Estado

| Etapa | Estado |
|---|---|
| `0-bootstrap` | **código listo y probado; sin aplicar** — ver [ADR 0006](docs/adr/0006-bootstrap-permanente-y-wif.md) y el [runbook](docs/runbooks/migrar-estado.md) |
| `1-org` | pendiente |
| `2-security` | pendiente |
| `3-networks` | **código listo y probado; `shared` y `dev` desplegados en sandbox** — ver [AVANCE](docs/red/AVANCE.md) |
| `4-projects` | pendiente |
| `5-workloads` | pendiente |

## Estructura

```
modules/                  módulos reutilizables (sin estado propio)
  network-hub/  network-spoke/  firewall/  dns/  hybrid-connectivity/  cloud-armor/
stages/0-bootstrap/       estado remoto, cuentas del pipeline, Workload Identity
stages/3-networks/envs/   raíces desplegables; se aplican en este orden:
  shared/ (hub)  ->  dev/  qa/  prod/
docs/red/                 plan de IPs, diagrama y avance
docs/adr/                 decisiones de arquitectura
docs/runbooks/            procedimientos (migrar el estado al bucket)
scripts/verificar.sh      todas las verificaciones en local
```

## Verificar

```bash
./scripts/verificar.sh
```

Necesita Terraform `>= 1.9`, `tflint` y `checkov`. No usa GCP.
# RetoBanorteTerraform
