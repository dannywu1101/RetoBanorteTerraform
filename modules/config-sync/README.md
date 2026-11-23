# config-sync

GitOps con Config Sync (ADR 0014): el clúster **jala** sus manifiestos de un
paquete en Artifact Registry, fijado por digest. Nadie entra al clúster desde
fuera para desplegar.

- Registra el clúster en la fleet del proyecto y activa Config Sync por la API
  de Google: Terraform no necesita llegar al plano de control.
- El paquete se indica **por digest**. Promover a un entorno es cambiar
  `package_digest` por pull request.
- Cuenta propia de solo lectura, sin llaves (Workload Identity).
- `prevent_drift`: lo que alguien cambie a mano se revierte.

> ⚠️ La función Config Sync es **una sola por proyecto**. En sandbox, donde los
> entornos comparten proyecto, solo una raíz la crea (`create_feature`).

> ⚠️ **Probado a medias contra un clúster real** (ADR 0014): el módulo se aplica
> y Config Sync se instala y arranca; falta ver el paquete aplicado.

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
| [google_artifact_registry_repository_iam_member.reader](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/artifact_registry_repository_iam_member) | resource |
| [google_gke_hub_feature.configmanagement](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/gke_hub_feature) | resource |
| [google_gke_hub_feature_membership.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/gke_hub_feature_membership) | resource |
| [google_gke_hub_membership.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/gke_hub_membership) | resource |
| [google_service_account.reconciler](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account) | resource |
| [google_service_account_iam_member.workload_identity](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account_iam_member) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cluster_id"></a> [cluster\_id](#input\_cluster\_id) | ID del clúster (salida cluster\_id del módulo gke): projects/<p>/locations/<r>/clusters/<nombre>. | `string` | n/a | yes |
| <a name="input_create_feature"></a> [create\_feature](#input\_create\_feature) | Crea la función Config Sync de la fleet. Es una sola por proyecto: si otra raíz del mismo proyecto ya la creó, va en false. | `bool` | `true` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias de Banorte. | `map(string)` | n/a | yes |
| <a name="input_package"></a> [package](#input\_package) | Ruta del paquete de manifiestos en Artifact Registry, sin etiqueta ni digest: <región>-docker.pkg.dev/<proyecto>/<repositorio>/<paquete>. | `string` | n/a | yes |
| <a name="input_package_digest"></a> [package\_digest](#input\_package\_digest) | Digest del paquete aprobado (sha256:...). Cambiarlo por pull request es promover a este entorno. | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto del clúster (y de su fleet). | `string` | n/a | yes |
| <a name="input_repository_location"></a> [repository\_location](#input\_repository\_location) | Región del repositorio de paquetes. | `string` | `"us-central1"` | no |
| <a name="input_repository_name"></a> [repository\_name](#input\_repository\_name) | Repositorio de Artifact Registry donde vive el paquete; la cuenta de Config Sync recibe lectura sobre él. | `string` | n/a | yes |
| <a name="input_workload_identity_pool"></a> [workload\_identity\_pool](#input\_workload\_identity\_pool) | Pool de Workload Identity del clúster (salida workload\_identity\_pool del módulo gke). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_membership_id"></a> [membership\_id](#output\_membership\_id) | Membresía del clúster en la fleet. |
| <a name="output_service_account"></a> [service\_account](#output\_service\_account) | Cuenta con la que Config Sync lee el paquete. |
| <a name="output_synced_package"></a> [synced\_package](#output\_synced\_package) | Paquete que el clúster jala, con su digest. |
<!-- END_TF_DOCS -->
