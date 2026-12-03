# org-policies

Políticas de organización (API v2, `google_org_policy_policy`) para una
organización, carpeta o proyecto. Cubren las prohibiciones de la sección 3.3 de
CLAUDE.md:

- Sin llaves de cuentas de servicio (`iam.disableServiceAccountKeyCreation`).
- Sin red `default` en proyectos nuevos (`compute.skipDefaultNetworkCreation`).
- Sin IP pública en VMs (`compute.vmExternalIpAccess`, niega todo).
- Solo us-central1 y us-east4 (`gcp.resourceLocations`).

Con `dry_run = true` las políticas solo se auditan (`dry_run_spec`). **Ojo:**
GCP solo acepta `dry_run_spec` con constraints administradas (`*.managed.*`) y
cuatro heredadas (`gcp.restrictServiceUsage`, `gcp.restrictEndpointUsage`,
`gcp.restrictTLSVersion`, `gcp.restrictTLSCipherSuites`)
([dry-run](https://docs.cloud.google.com/resource-manager/docs/organization-policy/dry-run-policy)).
Las constraints por defecto son heredadas: una validación rechaza `dry_run = true`
con ellas o con `allowed_locations` para que no falle hasta el apply.

> Nombres de constraints cotejados el 2 dic 2026 con la
> [lista oficial](https://docs.cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints).
> `mock_provider` no los valida: falta verlos en un apply real.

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
| [google_org_policy_policy.boolean](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/org_policy_policy) | resource |
| [google_org_policy_policy.deny_all](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/org_policy_policy) | resource |
| [google_org_policy_policy.locations](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/org_policy_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_allowed_locations"></a> [allowed\_locations](#input\_allowed\_locations) | Regiones permitidas para crear recursos (gcp.resourceLocations). Lista vacía = no se crea la política. | `list(string)` | <pre>[<br/>  "us-central1",<br/>  "us-east4"<br/>]</pre> | no |
| <a name="input_boolean_constraints"></a> [boolean\_constraints](#input\_boolean\_constraints) | Constraints booleanas que se fuerzan (enforce = TRUE), sin el prefijo constraints/. Las políticas extra de la decisión 5 las pasa la raíz 1-org. | `set(string)` | <pre>[<br/>  "iam.disableServiceAccountKeyCreation",<br/>  "compute.skipDefaultNetworkCreation"<br/>]</pre> | no |
| <a name="input_deny_all_constraints"></a> [deny\_all\_constraints](#input\_deny\_all\_constraints) | Constraints de lista a las que se les niega todo valor (deny\_all = TRUE), sin el prefijo constraints/. | `set(string)` | <pre>[<br/>  "compute.vmExternalIpAccess"<br/>]</pre> | no |
| <a name="input_dry_run"></a> [dry\_run](#input\_dry\_run) | true = las políticas solo se auditan (dry\_run\_spec) y no se aplican. Solo vale con constraints administradas (*.managed.*) o las cuatro heredadas que admiten modo de prueba, y sin allowed\_locations. | `bool` | `false` | no |
| <a name="input_parent"></a> [parent](#input\_parent) | Dónde se aplican las políticas: organizations/<n>, folders/<n> o projects/<id>. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_policy_names"></a> [policy\_names](#output\_policy\_names) | Nombre completo de cada política creada (<parent>/policies/<constraint>), por constraint. |
<!-- END_TF_DOCS -->