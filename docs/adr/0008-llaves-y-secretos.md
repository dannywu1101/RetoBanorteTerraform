# ADR 0008 — Llaves propias por entorno y secreto de la VPN

- **Estado:** aceptada.
- **Fecha:** 2026-11-19

## Contexto

- **Regla 4 de CLAUDE.md:** todo recurso de datos cifrado con CMEK de Cloud KMS, no con la llave por defecto de Google.
- **§3.5:** Cloud SQL, Memorystore, Storage y Filestore con llaves propias; HA y réplica en us-east4; Secret Manager para contraseñas y tokens; rotación cada 90 días.
- **§3.5:** prod dentro de un perímetro de VPC Service Controls.
- No hay organización de GCP (pendiente 2): se trabaja en un solo proyecto sandbox.

## Decisión

`stages/2-security` crea, con el módulo nuevo `modules/kms`:

| Keyring | Región | Llaves |
|---|---|---|
| `bnt-dev-sec-usc1-kr` | us-central1 | `sql`, `gcs`, `gke`, `secrets` |
| `bnt-qa-sec-usc1-kr` | us-central1 | `sql`, `gcs`, `gke`, `secrets` |
| `bnt-prod-sec-usc1-kr` | us-central1 | `sql`, `gcs`, `gke`, `secrets` |
| `bnt-prod-sec-use4-kr` | us-east4 | `sql`, `gcs`, `gke`, `secrets` (réplica de DR) |
| `bnt-common-sec-usc1-kr` | us-central1 | `secrets` |
| `bnt-common-sec-use4-kr` | us-east4 | `secrets` |

18 llaves en total, todas con rotación de 90 días y `prevent_destroy`.

- **Una llave por servicio y entorno:** si una llave se compromete o se desactiva, solo afecta a un servicio de un entorno.
- **Cada llave solo para su agente:** `sql` → agente de Cloud SQL; `gcs` → agente de Storage; `gke` → agentes de GKE y de Compute (discos de los nodos); `secrets` → agente de Secret Manager. Solo `cryptoKeyEncrypterDecrypter`, nunca administración. La validación del módulo rechaza permisos a personas.
- **Keyrings `common`:** la VPN pertenece al hub, no a un entorno; su secreto se cifra con llaves propias de `common` en las dos regiones donde se replica.
- **Secreto `bnt-common-vpn-psk`:** se crea **vacío**, replicado en us-central1 y us-east4 con CMEK. 3-networks lo usa con `vpn_shared_secret_id`.

Se agregó el proveedor `google-beta` (permitido por la especificación) solo para `google_project_service_identity`, que crea los agentes de Cloud SQL y Secret Manager antes de que se usen esos servicios.

## Lo que no se hizo y por qué

| Pendiente | Motivo |
|---|---|
| **VPC Service Controls** (perímetro de prod) | Las políticas de Access Context Manager cuelgan de `organizations/<ID>`. En sandbox no hay organización. Bloqueado por el pendiente 2 de CLAUDE.md. |
| Llaves para Memorystore y Filestore | Se agregan en el sprint 7, cuando se diseñen esos servicios. |
| 2-security en el pipeline | La cuenta de apply no tiene permisos de KMS; por ahora se aplica a mano una sola vez (como 0-bootstrap). Agregarla al pipeline exige darle `roles/cloudkms.admin`. |

## Deuda manual (regla 6)

- **El valor del secreto de la VPN lo carga una persona** (ver [runbook](../runbooks/cargar-secreto-vpn.md)). Generarlo con Terraform lo dejaría en el estado; dejarlo en tfvars viola §5. La carga manual es la opción con menos exposición.

## Consecuencias

- Las llaves **no se pueden borrar nunca**: esta etapa es permanente, como 0-bootstrap. Costo aproximado: 18 llaves × 0.06 USD/mes ≈ 1 USD al mes.
- 5-workloads usa `kms_keys["<entorno>-<región>"]["<servicio>"]` para cifrar Cloud SQL, buckets, GKE y discos.
- En landing zone, cada entorno tendría su propio proyecto de seguridad; el código ya separa keyrings por entorno, así que el cambio sería de `project_id` por keyring.
