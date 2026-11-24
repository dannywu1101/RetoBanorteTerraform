# iam

Permisos de IAM para grupos y cuentas de servicio sobre una carpeta, una
organización o un proyecto (CLAUDE.md §3.2: permisos a grupos, nunca a personas).

- **Aditivo:** usa `*_iam_member`, nunca recursos autoritativos, para no borrar
  los permisos de los agentes de Google.
- Crea un solo tipo de recurso según `scope`; `for_each` sobre `"<alias>/<rol>"`.
- La validación rechaza miembros que no sean `group:` o `serviceAccount:`, los
  roles básicos (`owner`, `editor`, `viewer`) y roles repetidos.

> Algunos roles solo se pueden dar a nivel de organización (p. ej.
> `orgpolicy.policyAdmin`). Este módulo no lo comprueba: lo valida GCP al aplicar.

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
| [google_folder_iam_member.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/folder_iam_member) | resource |
| [google_organization_iam_member.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/organization_iam_member) | resource |
| [google_project_iam_member.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bindings"></a> [bindings](#input\_bindings) | Permisos por alias: alias => { member, roles }. El alias es fijo para que el plan funcione aunque el miembro aún no se conozca. Solo grupos y cuentas de servicio (CLAUDE.md §3.2). | <pre>map(object({<br/>    member = string<br/>    roles  = list(string)<br/>  }))</pre> | n/a | yes |
| <a name="input_scope"></a> [scope](#input\_scope) | Nivel donde se dan los permisos: folder, organization o project. | `string` | `"folder"` | no |
| <a name="input_target_id"></a> [target\_id](#input\_target\_id) | Destino de los permisos: folders/<n>, organizations/<n> o ID de proyecto, según scope. TODO: los IDs reales dependen de 1-org (decisiones pendientes 2 y 3 de CLAUDE.md). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_bindings"></a> [bindings](#output\_bindings) | Permisos concedidos: clave '<alias>/<rol>' => { member, role }. |
<!-- END_TF_DOCS -->