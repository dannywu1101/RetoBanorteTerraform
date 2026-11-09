# firewall

Reglas base de firewall de una VPC (hub o spoke). Niega todo por defecto.

| Prioridad | Regla | Acción | Origen | Puertos |
|---|---|---|---|---|
| 500 | `deny-other-envs` | deny | /16 de los otros entornos | todos |
| 1000 | `allow-iap-admin` | allow | 35.235.240.0/20 (IAP) | tcp 22, 3389 |
| 1100 | `allow-health-checks` | allow | 35.191.0.0/16, 130.211.0.0/22 | tcp |
| 2000 | `allow-internal` | allow | bloques del propio entorno | todos |
| 3000 | `allow-onprem` | allow | on-prem | solo `onprem_allowed_ports` |
| 10000+ | `extra_ingress_rules` | variable | variable | variable |
| 2000000000 | `deny-all-ingress` | deny | 0.0.0.0/0 | todos |

Todas las reglas llevan logging. Las reglas de firewall policy no admiten
etiquetas, por eso este módulo no recibe `labels`.

## Dos formas de aplicarlas

- `use_hierarchical_policy = false` (por defecto): política de red asociada a la
  VPC. Funciona sin permisos de organización.
- `use_hierarchical_policy = true`: política jerárquica en la carpeta
  (`folder_id`). Requiere permisos de organización.

Como la política termina en deny-all, los puertos de las aplicaciones
(sprints 6 y 7) se abren con `extra_ingress_rules`, no con reglas sueltas.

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
| [google_compute_firewall_policy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall_policy) | resource |
| [google_compute_firewall_policy_association.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall_policy_association) | resource |
| [google_compute_firewall_policy_rule.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall_policy_rule) | resource |
| [google_compute_network_firewall_policy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_firewall_policy) | resource |
| [google_compute_network_firewall_policy_association.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_firewall_policy_association) | resource |
| [google_compute_network_firewall_policy_rule.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_firewall_policy_rule) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_enable_logging"></a> [enable\_logging](#input\_enable\_logging) | Activa el registro de cada regla (requisito del diseño). | `bool` | `true` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno de la VPC: common (hub), dev, qa o prod. Se usa en los nombres. | `string` | n/a | yes |
| <a name="input_extra_ingress_rules"></a> [extra\_ingress\_rules](#input\_extra\_ingress\_rules) | Reglas de ingreso adicionales (p. ej. balanceador -> app en el sprint 6). Llave = nombre de la regla. | <pre>map(object({<br/>    priority    = number<br/>    action      = string<br/>    description = string<br/>    src_ranges  = list(string)<br/>    layer4 = list(object({<br/>      protocol = string<br/>      ports    = optional(list(string), [])<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_folder_id"></a> [folder\_id](#input\_folder\_id) | Carpeta donde se aplica la política jerárquica, con formato folders/<número>. Obligatoria si use\_hierarchical\_policy = true. | `string` | `null` | no |
| <a name="input_internal_cidrs"></a> [internal\_cidrs](#input\_internal\_cidrs) | Bloques del propio entorno; el tráfico entre ellos se permite. | `list(string)` | n/a | yes |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID o self-link de la VPC a la que se asocia la política. | `string` | n/a | yes |
| <a name="input_onprem_allowed_ports"></a> [onprem\_allowed\_ports](#input\_onprem\_allowed\_ports) | Protocolos y puertos que on-prem puede alcanzar. Vacío = on-prem no entra. Ejemplo: [{ protocol = "tcp", ports = ["443"] }]. | <pre>list(object({<br/>    protocol = string<br/>    ports    = optional(list(string), [])<br/>  }))</pre> | `[]` | no |
| <a name="input_onprem_cidrs"></a> [onprem\_cidrs](#input\_onprem\_cidrs) | Bloques de las oficinas y el datacenter on-prem. | `list(string)` | <pre>[<br/>  "192.168.0.0/16"<br/>]</pre> | no |
| <a name="input_other_env_cidrs"></a> [other\_env\_cidrs](#input\_other\_env\_cidrs) | Bloques de los demás entornos; su ingreso se niega de forma explícita (defensa en profundidad). | `list(string)` | `[]` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto de la VPC a proteger. | `string` | n/a | yes |
| <a name="input_use_hierarchical_policy"></a> [use\_hierarchical\_policy](#input\_use\_hierarchical\_policy) | true = política jerárquica en la carpeta (requiere permisos de organización). false = política de red en la VPC. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_policy_id"></a> [policy\_id](#output\_policy\_id) | ID de la política de firewall creada. |
| <a name="output_policy_name"></a> [policy\_name](#output\_policy\_name) | Nombre de la política de firewall. |
| <a name="output_policy_type"></a> [policy\_type](#output\_policy\_type) | Tipo de política aplicada: network o hierarchical. |
| <a name="output_rule_priorities"></a> [rule\_priorities](#output\_rule\_priorities) | Reglas activas y su prioridad (nombre => prioridad). |
<!-- END_TF_DOCS -->
