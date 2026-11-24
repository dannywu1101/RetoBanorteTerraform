# folder

Carpetas de la organización de GCP (`google_folder`), una por cada entrada de
`folders`. La clave identifica la carpeta en el estado: quitar una no recrea las demás.

- Protegidas contra borrado por defecto (`deletion_protection = true`).
- Las carpetas no admiten etiquetas, por eso este módulo no recibe `labels`.
- El padre (`organizations/<n>` o `folders/<n>`) es una variable sin valor por defecto.
  TODO: el ID real de la organización depende de la decisión pendiente 3 (CLAUDE.md, sección 7).

> Código sin desplegar: no hay organización de GCP, así que ninguna raíz lo usa.

## Desviaciones respecto a la propuesta

La regla de nombre de la tabla (`^[a-z][a-z0-9-]{2,29}$`) exige 3 caracteres o más y
rechaza `qa`, una de las cinco carpetas de la jerarquía. Se dejó tal cual; en pruebas y
ejemplo esa carpeta se llama `qa-env`. Decidir si la regla baja a 2 caracteres.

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
| [google_folder.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/folder) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Si es true, Terraform no borra las carpetas (hay que desactivarlo antes de destruir). | `bool` | `true` | no |
| <a name="input_folders"></a> [folders](#input\_folders) | Carpetas a crear: clave (estable, p. ej. dev) => nombre visible. | `map(string)` | n/a | yes |
| <a name="input_parent"></a> [parent](#input\_parent) | Padre de las carpetas: organizations/<n> o folders/<n>. TODO: el ID real de la organización depende de la decisión pendiente 3 (CLAUDE.md, sección 7). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_folder_ids"></a> [folder\_ids](#output\_folder\_ids) | ID de cada carpeta por clave, con la forma folders/<n>. |
| <a name="output_folder_numbers"></a> [folder\_numbers](#output\_folder\_numbers) | Número de cada carpeta por clave (sin el prefijo folders/). |
<!-- END_TF_DOCS -->
