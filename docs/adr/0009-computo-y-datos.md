# ADR 0009 — Cómputo y datos: GKE Autopilot y Cloud SQL con DR

- **Estado:** aceptada.
- **Fecha:** 2026-11-19

## Contexto

§3.5 de CLAUDE.md: la aplicación corre sin IP pública, con Shielded VM y
Workload Identity; los datos solo con IP privada, cifrados con llaves propias,
con HA y réplica en us-east4. Metas: 99.9 % de disponibilidad, RPO ≤ 15 min,
RTO ≤ 4 h. El sandbox se paga por uso, así que el costo pesa.

## Decisión

Módulos `gke`, `cloud-sql` y `storage`, y raíces `stages/5-workloads/envs/{dev,prod}`.

| Pieza | dev | prod |
|---|---|---|
| GKE | Autopilot privado, us-central1 | Igual, con protección contra borrado |
| Cloud SQL | PostgreSQL 18, `db-f1-micro`, ZONAL | `db-custom-2-7680`, **REGIONAL** (failover automático) + **réplica en us-east4** |
| Respaldos | Diarios, 30 retenidos, PITR 7 días, en us-central1 | Igual |
| Bucket de datos | CMEK, versionado, sin acceso público | Igual |
| Identidad de la app | Cuenta `bnt-<env>-app` vía Workload Identity (`app/app`) | Igual |

- **Autopilot:** Google administra los nodos; Shielded VM, Workload Identity, GKE metadata server y Dataplane V2 vienen siempre activos. Nodos sin IP pública; el plano de control solo acepta rangos autorizados (por defecto ninguno). Secrets cifrados con la llave `gke`. Nodos con cuenta propia y roles mínimos.
- **Cloud SQL:** solo IP privada (PSA de 3-networks), `TRUSTED_CLIENT_CERTIFICATE_REQUIRED` (el Auth Proxy lo cumple), CMEK, banderas CIS 6.2 (pgaudit, logs de conexiones y bloqueos). **Login por IAM** con la cuenta de la app: no hay contraseñas en código ni en estado.
- **RPO:** PITR con logs de transacciones permite volver a cualquier minuto (meta ≤ 15 min). **RTO:** promover la réplica de us-east4 tarda minutos (runbook `conmutacion-dr.md`).

> **Actualización (ADR 0013):** en dev el plano de control sí es alcanzable desde internet por su endpoint DNS, protegido con IAM, para que el pipeline despliegue. El endpoint por IP sigue sin redes autorizadas.

## Costo y despliegue

Se despliega **solo dev**. prod (HA + réplica) se levanta para el simulacro de DR o la demo y se destruye después (`deletion_protection = false` a propósito).

## Pendientes

| Pendiente | Motivo |
|---|---|
| Balanceador global + Cloud Armor + certificado | Necesita un dominio de Banorte |
| ~~Binary Authorization ("solo imágenes firmadas")~~ | Resuelto en el ADR 0011 |
| GKE de DR en us-east4 | La subred de DR no tiene rangos de GKE reservados (ADR 0003) |
| CMEK de los discos de arranque de los nodos | Autopilot no expone esa opción en este módulo; los Secrets sí van con CMEK |
| qa | Misma forma que dev; se genera cuando haga falta |
| 5-workloads en el pipeline | La cuenta de apply no tiene roles de GKE ni Cloud SQL todavía |

## Supresiones de checkov (con motivo en el código)

GKE: `CKV_GCP_65` (Google Groups requiere Workspace de Banorte), `CKV_GCP_24` (PodSecurityPolicy retirada), `CKV_GCP_12`, `CKV_GCP_61`, `CKV_GCP_69` (Autopilot los gestiona). Storage: `CKV_GCP_62` (audit logs de 0-bootstrap).
