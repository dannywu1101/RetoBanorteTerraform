# Políticas como código (OPA / Conftest)

Criterios del reto que cubre:

- "El pipeline bloquea un PR que viola una política, p. ej. bucket público".
- "Políticas como código: el plan en JSON se evalúa con OPA/Conftest".

**Resultado (26 nov 2026, MEDIDO):** el PR de demostración #143 agregó un bucket público en `5-workloads/dev`. El workflow **Políticas** lo rechazó con la regla `bucket_publico` (corrida 45749979943). El PR se cerró sin fusionar. Checkov también lo rechazó en el job `verificar` del CI. Son dos controles independientes.

## Cómo funciona

1. En cada pull request hacia `main`, el workflow `.github/workflows/politicas.yml` corre un job por cada raíz de `TF_ROOTS`. Hace un `terraform plan` con la cuenta de **solo lectura**, luego `terraform show -json` del plan, y al final `conftest test -p policies plan.json`.
2. Si alguna regla devuelve un mensaje `deny`, el job falla y el PR queda en rojo. El resultado también queda en el resumen del job.
3. Este workflow es **independiente del CI** (`ci.yml`). En el CI, el job `plan` espera a `verificar` (checkov). Si checkov rechaza, el `plan` del CI se salta. Políticas corre igual.
4. El plan y su JSON no se suben como artefacto, porque traen valores del estado. Los mensajes de las reglas solo llevan la dirección del recurso y el nombre de la regla. No llevan el ID del proyecto, nombres de buckets ni cuentas.
5. Conftest 0.71.1 se instala con `.github/actions/setup-conftest`, fijado por versión y SHA-256. El checksum sale del `checksums.txt` publicado en esa versión.

### Las reglas (`policies/`, Rego v1, paquete `main`)

Se evalúan todos los recursos administrados que siguen existiendo después del plan: los que se crean, los que cambian y también los que no cambian (`no-op`). Así se revisa también lo que ya está desplegado. Los data sources y los recursos que se borran no cuentan.

| Regla | Archivo | Rechaza |
|---|---|---|
| `bucket_publico` | `bucket_publico.rego` | `allUsers` o `allAuthenticatedUsers` en `google_storage_bucket_iam_member`, `_binding` o `_policy` (ahí se lee el JSON de `policy_data`). También en las ACL de bucket y de objetos (`*_access_control`, `*_acl`). Y todo `google_storage_bucket` sin `public_access_prevention = "enforced"`: si no se declara, GCP usa `inherited`. |
| `shielded_vm` | `shielded_vm.rego` | `google_compute_instance`, `google_compute_instance_template` o `google_compute_region_instance_template` que no tenga encendidos `enable_secure_boot`, `enable_vtpm` y `enable_integrity_monitoring`. Sin el bloque, el proveedor deja secure boot apagado. |
| `etiquetas` | `etiquetas.rego` | Recurso que admite etiquetas y no trae `env`, `app`, `owner`, `cost_center` y `managed_by`, cada una con un valor no vacío. |

### Qué recursos "admiten etiquetas" y qué falsos positivos se evitaron

Se miró el plan JSON real de las 5 raíces del pipeline para decidirlo.

- **Criterio:** el recurso tiene el atributo `terraform_labels` en el plan. El proveedor de Google lo agrega solo a los recursos con etiquetas de GCP.
- **`google_monitoring_notification_channel`** queda **excluido**. Ese recurso usa `labels` para la configuración del canal (por ejemplo, el correo), no para etiquetas, y no tiene `terraform_labels`. Una regla basada en `labels` lo habría rechazado en `6-observability`.
- **`google_container_cluster`** sí se revisa. Sus etiquetas se llaman `resource_labels`, pero el plan trae `terraform_labels`. Una regla basada en `labels` no lo habría revisado.
- **`google_sql_database_instance`** no tiene `terraform_labels`; sus etiquetas están en `settings[0].user_labels`. Es un caso aparte en la regla.
- **Valores por conocer.** Una etiqueta cuyo valor se conocerá hasta el apply (`after_unknown`) cuenta como presente. Si todo `terraform_labels` es desconocido, el recurso no se juzga.
- **Claves extra** como `goog-terraform-provisioned`, que agrega el proveedor, se ignoran.
- Los recursos sin etiquetas de GCP no se revisan: redes, subredes, reglas de firewall, llaveros de KMS, permisos IAM, alertas, cuentas de servicio y otros.

## Cómo probarlas

En local, sin GCP:

```bash
./scripts/verificar.sh politicas   # conftest fmt --check y conftest verify
./scripts/verificar.sh             # todo (también corre en el job verificar del CI)
```

- `policies/politicas_test.rego` tiene 24 casos que pasan y que fallan para las tres reglas. Incluye los falsos positivos de arriba.
- Se comprobó por mutación que las pruebas detectan cambios en las reglas. Al quitar los miembros públicos fallan 5 pruebas; al aceptar etiquetas vacías falla 1; al quitar `enable_vtpm` falla 1.

Contra un plan real (necesita credenciales de solo lectura):

```bash
terraform -chdir=<raíz> plan -lock=false -out=/tmp/plan.tfplan
terraform -chdir=<raíz> show -json /tmp/plan.tfplan > /tmp/plan.json
conftest test -p policies /tmp/plan.json
```

Se corrió así en local el 26 nov 2026, con 0 fallas en todos estos planes:

- las 5 raíces del pipeline, todas con "No changes";
- `3-networks/qa` y `3-networks/prod`, que crean 21 y 22 recursos;
- `5-workloads/dev` con LLM, Redis, Cloud Run y balanceador interno encendidos (`-var`), que crea 31 recursos.

Con violaciones inyectadas en esos JSON, las tres reglas disparan: `allUsers`, prevención `inherited`, secure boot apagado y etiquetas faltantes en Redis, Cloud SQL y GKE.

**No probado:** `5-workloads/prod`. Su plan local falla porque no existe la red de prod (solo quedan los 3 restos de PSA).

## Evidencia: PR de demostración

- PR: https://github.com/dannywu1101/RetoBanorteTerraform/pull/143 (rama `demo/bucket-publico`, cerrado sin fusionar).
- Cambio: `stages/5-workloads/envs/dev/demo-bucket-publico.tf`. Es un bucket con las 5 etiquetas, sin `public_access_prevention` y con `allUsers` como `roles/storage.objectViewer`. No guarda datos.
- Corrida del workflow Políticas: **45749979943** (commit `f98de72`, 26 nov 2026, 03:36:15 a 03:36:44 UTC).
  - Job `conftest (workloads-dev)`: **falla**.
  - Los jobs de `security`, `observability`, `shared` y `dev` pasan.

Salida del rechazo (log del job; Conftest 0.71.1):

```text
FAIL - plan.json - main - google_storage_bucket.demo_publico: el bucket debe declarar public_access_prevention = "enforced" [bucket_publico]
FAIL - plan.json - main - google_storage_bucket_iam_member.demo_publico_lectura: da acceso público (allUsers) a un bucket de Cloud Storage [bucket_publico]
4 tests, 2 passed, 0 warnings, 2 failures, 0 exceptions
##[error]Process completed with exit code 1.
```

Segundo control: checkov en el job `verificar` del CI, corrida 45749979998, **falla**. El job `plan` del CI se saltó por eso, pero Políticas corrió igual.

```text
Passed checks: 796, Failed checks: 4, Skipped checks: 67
CKV_GCP_78  (versioning)                  google_storage_bucket.demo_publico
CKV_GCP_62  (access logs)                 google_storage_bucket.demo_publico
CKV_GCP_114 (public access prevention)    google_storage_bucket.demo_publico
CKV_GCP_28  (bucket público)              google_storage_bucket_iam_member.demo_publico_lectura
```

En el PR de las políticas (#142), CI y Políticas pasaron en las 5 raíces.

## Límites

- **Sin protección de rama, un PR en rojo no impide fusionar.** El repo es privado en plan gratuito, sin protección de rama (ADR 0007). El pipeline marca el PR en rojo, pero GitHub no bloquea el botón de fusionar. Es la misma situación que con checkov.
- Las reglas solo ven lo que está en `TF_ROOTS`. `1-org`, `4-projects` y `0-bootstrap` no pasan por el workflow.
- La regla de etiquetas confía en `terraform_labels`. Si un recurso tiene etiquetas de GCP con otro nombre y sin `terraform_labels`, hay que agregarlo como caso aparte, como Cloud SQL.
