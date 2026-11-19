# kms

Un keyring de Cloud KMS con sus llaves, para cifrar datos con llaves propias
(CMEK, regla 4 de CLAUDE.md).

- Todas las llaves rotan cada 90 días como máximo.
- Cada llave se da con `roles/cloudkms.cryptoKeyEncrypterDecrypter` solo a los
  miembros de su lista (normalmente los service agents de Google). La validación
  rechaza permisos a personas (`user:`).
- Las llaves tienen `prevent_destroy`.

> ⚠️ En GCP **los keyrings y las llaves no se pueden borrar**. `destroy` solo
> desactiva las versiones de la llave y dejaría ilegibles los datos cifrados.
> Elige bien los nombres: no se pueden reutilizar.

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
| [google_kms_crypto_key.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key) | resource |
| [google_kms_crypto_key_iam_member.encrypter_decrypter](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key_iam_member) | resource |
| [google_kms_key_ring.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_key_ring) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_keyring_name"></a> [keyring\_name](#input\_keyring\_name) | Nombre del keyring, p. ej. bnt-prod-sec-usc1-kr. Los keyrings no se pueden borrar ni renombrar. | `string` | n/a | yes |
| <a name="input_keys"></a> [keys](#input\_keys) | Llaves del keyring: nombre de la llave => { alias => miembro IAM } que puede cifrar y descifrar con ella (normalmente service agents de Google). El alias es fijo para que el plan funcione aunque el email del agente aún no se conozca. | `map(map(string))` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte (se aplican a las llaves; los keyrings no admiten etiquetas). | `map(string)` | n/a | yes |
| <a name="input_location"></a> [location](#input\_location) | Región del keyring. Debe coincidir con la región de los datos que cifra. | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto donde vive el keyring. | `string` | n/a | yes |
| <a name="input_rotation_period"></a> [rotation\_period](#input\_rotation\_period) | Cada cuánto rotan las llaves, en segundos con sufijo s. CLAUDE.md fija 90 días como máximo (7776000s). | `string` | `"7776000s"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_key_ids"></a> [key\_ids](#output\_key\_ids) | ID de cada llave por nombre; es lo que piden Cloud SQL, Storage, GKE y Secret Manager para CMEK. |
| <a name="output_keyring_id"></a> [keyring\_id](#output\_keyring\_id) | ID del keyring. |
<!-- END_TF_DOCS -->
