# gcp-datacenter

Datacenter virtual en Google Cloud con Terraform para Banorte (Proyecto
Integrador, Tec de Monterrey).

## Estado

| Etapa | Estado |
|---|---|
| `0-bootstrap` | **en `main`; sin aplicar** — ver [ADR 0006](docs/adr/0006-bootstrap-permanente-y-wif.md) y el [runbook](docs/runbooks/migrar-estado.md) |
| `1-org` | pendiente |
| `2-security` | **código listo y probado; sin aplicar** (KMS y Secret Manager; VPC-SC requiere organización) — ver [ADR 0008](docs/adr/0008-llaves-y-secretos.md) |
| `3-networks` | **código listo y probado; `shared` y `dev` desplegados en sandbox** — ver [AVANCE](docs/red/AVANCE.md) |
| `4-projects` | pendiente |
| `5-workloads` | **código listo y probado para dev y prod; sin aplicar** — ver [ADR 0009](docs/adr/0009-computo-y-datos.md) |
| CI/CD | **workflows escritos; sin ejecutar** (se encienden con `PIPELINE_ENABLED`) — ver [ADR 0007](docs/adr/0007-pipeline-sin-github-pro.md) |

## Estructura

```
modules/                  módulos reutilizables (sin estado propio)
  network-hub/  network-spoke/  firewall/  dns/  hybrid-connectivity/  cloud-armor/  kms/  gke/  cloud-sql/  storage/
stages/0-bootstrap/       estado remoto, cuentas del pipeline, Workload Identity
stages/2-security/        llaves KMS por entorno y secreto de la VPN
stages/5-workloads/envs/  GKE, Cloud SQL y bucket de datos por entorno (dev, prod)
stages/6-observability/   logs centralizados, alertas y tablero
stages/3-networks/envs/   raíces desplegables; se aplican en este orden:
  shared/ (hub)  ->  dev/  qa/  prod/
docs/red/                 plan de IPs, diagrama y avance
docs/adr/                 decisiones de arquitectura
docs/runbooks/            procedimientos (migrar el estado y encender el pipeline)
.github/workflows/        CI en pull requests, apply en main, drift diario, alerta de push directo
scripts/verificar.sh      todas las verificaciones en local
```

## Verificar

```bash
./scripts/verificar.sh
```

Necesita Terraform `>= 1.9`, `tflint` y `checkov`. No usa GCP.
# RetoBanorteTerraform
