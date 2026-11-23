# artifact-registry

Repositorio Docker en Artifact Registry para las imágenes que construye y
firma el pipeline (ADR 0012).

- Cifrado con llave propia (CMEK, regla 4); la llave debe estar en la misma
  región que el repositorio.
- **Etiquetas inmutables:** una etiqueta publicada no se puede mover a otra
  imagen.
- `writers` y `readers` reciben solo cuentas de servicio o grupos; nunca
  personas ni `allUsers`.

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
| [google_artifact_registry_repository.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/artifact_registry_repository) | resource |
| [google_artifact_registry_repository_iam_member.reader](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/artifact_registry_repository_iam_member) | resource |
| [google_artifact_registry_repository_iam_member.writer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/artifact_registry_repository_iam_member) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_kms_key"></a> [kms\_key](#input\_kms\_key) | Llave KMS (salida kms\_keys[...]["ar"] de 2-security) que cifra las imágenes. Debe estar en la misma región que el repositorio. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_location"></a> [location](#input\_location) | Región del repositorio. | `string` | `"us-central1"` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto donde vive el repositorio. | `string` | n/a | yes |
| <a name="input_readers"></a> [readers](#input\_readers) | Quién puede bajar imágenes: alias => miembro IAM. Las cuentas con artifactregistry.reader a nivel de proyecto (los nodos de GKE) no necesitan estar aquí. | `map(string)` | `{}` | no |
| <a name="input_repository_id"></a> [repository\_id](#input\_repository\_id) | Nombre del repositorio. | `string` | `"bnt-common-images"` | no |
| <a name="input_writers"></a> [writers](#input\_writers) | Quién puede subir imágenes: alias => miembro IAM (normalmente la cuenta del pipeline de build). El alias es fijo para que el plan funcione aunque el email aún no se conozca. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_id"></a> [id](#output\_id) | ID del repositorio. |
| <a name="output_name"></a> [name](#output\_name) | Nombre del repositorio. |
| <a name="output_url"></a> [url](#output\_url) | Ruta para docker push/pull: <región>-docker.pkg.dev/<proyecto>/<repositorio>. |
<!-- END_TF_DOCS -->
