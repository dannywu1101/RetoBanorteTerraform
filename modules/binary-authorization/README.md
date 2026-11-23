# binary-authorization

Binary Authorization para que GKE solo corra imágenes firmadas (paso 4 del
Diagrama 3, CLAUDE.md §3.5). Decisión en el ADR 0011.

- Llave de firma asimétrica en Cloud KMS (`EC_SIGN_P256_SHA256`), con
  `prevent_destroy`.
- Nota de Container Analysis y attestor que verifican las firmas.
- Política del proyecto: **bloquea por defecto**; `cluster_rules` permite poner
  un clúster en `DRYRUN` (deja pasar y registra en auditoría).
- Las imágenes de sistema de Google quedan exentas.
- `signers` recibe solo cuentas de servicio o grupos, nunca personas.

> ⚠️ La política es **una sola por proyecto**: este módulo se llama una vez por
> proyecto. La llave de KMS no se puede borrar y **no rota sola** (las llaves
> asimétricas se rotan a mano).

Los clústeres aplican la política al activar `binary_authorization` en el
módulo `gke`.

## Uso

Ver [`examples/basic`](examples/basic/main.tf).

## Pruebas

```bash
terraform init -backend=false
terraform test
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_google"></a> [google](#requirement\_google) | ~> 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_google"></a> [google](#provider\_google) | 6.50.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google_binary_authorization_attestor.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/binary_authorization_attestor) | resource |
| [google_binary_authorization_attestor_iam_member.viewer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/binary_authorization_attestor_iam_member) | resource |
| [google_binary_authorization_policy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/binary_authorization_policy) | resource |
| [google_container_analysis_note.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_analysis_note) | resource |
| [google_container_analysis_note_iam_member.attacher](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_analysis_note_iam_member) | resource |
| [google_container_analysis_note_iam_member.occurrences_viewer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_analysis_note_iam_member) | resource |
| [google_kms_crypto_key.signer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key) | resource |
| [google_kms_crypto_key_iam_member.signer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key_iam_member) | resource |
| [google_kms_crypto_key_version.extra](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key_version) | resource |
| [google_kms_crypto_key_version.signer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/kms_crypto_key_version) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_attestor_name"></a> [attestor\_name](#input\_attestor\_name) | Nombre del attestor que verifica las firmas. | `string` | `"bnt-common-build-attestor"` | no |
| <a name="input_cluster_rules"></a> [cluster\_rules](#input\_cluster\_rules) | Excepciones a la regla por defecto (bloquear): "<región>.<clúster>" => ENFORCE (bloquea las imágenes sin firma) o DRYRUN (las deja pasar y lo registra en auditoría). | `map(string)` | `{}` | no |
| <a name="input_keyring_id"></a> [keyring\_id](#input\_keyring\_id) | ID del keyring donde se crea la llave de firma (salida kms\_keyrings[...] de 2-security). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte (se aplican a la llave; la nota, el attestor y la política no admiten etiquetas). | `map(string)` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto cuya política de Binary Authorization se administra (hay una sola por proyecto). | `string` | n/a | yes |
| <a name="input_signers"></a> [signers](#input\_signers) | Quién puede firmar imágenes: alias => miembro IAM. El alias es fijo para que el plan funcione aunque el email aún no se conozca. | `map(string)` | `{}` | no |
| <a name="input_signing_key_name"></a> [signing\_key\_name](#input\_signing\_key\_name) | Nombre de la llave de firma. Las llaves de KMS no se pueden borrar ni renombrar. | `string` | `"image-signing"` | no |
| <a name="input_signing_key_versions"></a> [signing\_key\_versions](#input\_signing\_key\_versions) | Versiones de la llave de firma que el attestor acepta. Normalmente una; durante una rotación, la vieja y la nueva (docs/runbooks/rotar-llave-firma.md). | `list(number)` | <pre>[<br/>  1<br/>]</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_attestor_id"></a> [attestor\_id](#output\_attestor\_id) | ID del attestor (projects/<proyecto>/attestors/<nombre>); es lo que pide gcloud al firmar. |
| <a name="output_attestor_name"></a> [attestor\_name](#output\_attestor\_name) | Nombre del attestor. |
| <a name="output_note_name"></a> [note\_name](#output\_note\_name) | Nota de Container Analysis donde se guardan las firmas. |
| <a name="output_signing_key_id"></a> [signing\_key\_id](#output\_signing\_key\_id) | ID de la llave de firma. |
| <a name="output_signing_key_version"></a> [signing\_key\_version](#output\_signing\_key\_version) | Versión más nueva de la llave: con ella se firma. |
| <a name="output_trusted_key_versions"></a> [trusted\_key\_versions](#output\_trusted\_key\_versions) | Versiones de la llave que el attestor acepta. |
<!-- END_TF_DOCS -->
