# cloud-armor

Política de Cloud Armor para el balanceador global (paso 2 del Diagrama 3:
"WAF OWASP, bots, DDoS").

| Prioridad | Regla | Acción |
|---|---|---|
| 100 | IPs bloqueadas (`blocked_ip_ranges`, opcional) | `deny(403)` |
| 900 | Log4Shell, CVE-2021-44228 (`cve-canary`) | `deny(403)`, **nunca en preview** |
| 1000+ | OWASP preconfiguradas (`waf_rules`; por defecto `sqli-v33-stable` y `xss-v33-stable`) | `deny(403)`, o solo registro con `waf_preview` |
| 2000 | Límite por IP (`rate_limit`; por defecto 100 peticiones / 60 s) | `throttle` → `429` |
| 2147483647 | Regla por defecto | `allow` |

También activa el análisis del cuerpo JSON (`json_parsing = STANDARD`) para que
el WAF inspeccione las APIs, y Adaptive Protection opcional.

## Lo que este módulo no hace

- **No se conecta a nada todavía.** La política se asigna al
  `google_compute_backend_service` del balanceador global en el sprint 6, cuando
  existan backends: `security_policy = module.<x>.policy_self_link`.
- **No crea el balanceador ni el certificado TLS.**
- `google_compute_security_policy` no admite etiquetas, por eso el módulo no
  recibe `labels`.

## Recomendación de uso

Activa `waf_preview = true` la primera semana de una aplicación nueva, revisa en
Cloud Logging qué peticiones legítimas habrían sido bloqueadas y después
apágalo. La regla de Log4j bloquea desde el primer día.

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
| [google_compute_security_policy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_security_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_blocked_ip_ranges"></a> [blocked\_ip\_ranges](#input\_blocked\_ip\_ranges) | Rangos de IP de clientes que se bloquean siempre (403), p. ej. orígenes de ataques conocidos. | `list(string)` | `[]` | no |
| <a name="input_enable_adaptive_protection"></a> [enable\_adaptive\_protection](#input\_enable\_adaptive\_protection) | Activa Adaptive Protection (detección de DDoS de capa 7 con aprendizaje automático). Las funciones completas requieren Cloud Armor Enterprise. | `bool` | `false` | no |
| <a name="input_env"></a> [env](#input\_env) | Entorno: dev, qa o prod. Se usa en el nombre de la política. | `string` | n/a | yes |
| <a name="input_log_level"></a> [log\_level](#input\_log\_level) | NORMAL o VERBOSE. VERBOSE registra qué parte de la petición disparó la regla (útil al afinar el WAF). | `string` | `"NORMAL"` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde vivirá el balanceador global (el de la aplicación, etapa 4-projects). | `string` | n/a | yes |
| <a name="input_rate_limit"></a> [rate\_limit](#input\_rate\_limit) | Límite de peticiones por IP de cliente. Al pasarlo se responde 429. null = sin límite. | <pre>object({<br/>    count        = number<br/>    interval_sec = number<br/>  })</pre> | <pre>{<br/>  "count": 100,<br/>  "interval_sec": 60<br/>}</pre> | no |
| <a name="input_waf_preview"></a> [waf\_preview](#input\_waf\_preview) | true = las reglas WAF solo registran (modo preview) y no bloquean. Útil la primera semana de una app nueva para detectar falsos positivos. La regla de Log4j siempre bloquea. | `bool` | `false` | no |
| <a name="input_waf_rules"></a> [waf\_rules](#input\_waf\_rules) | Reglas WAF preconfiguradas de OWASP (nombre => conjunto de reglas y sensibilidad 1-4). Mayor sensibilidad bloquea más, pero con más falsos positivos. | <pre>map(object({<br/>    rule_set    = string<br/>    sensitivity = optional(number, 1)<br/>  }))</pre> | <pre>{<br/>  "sqli": {<br/>    "rule_set": "sqli-v33-stable"<br/>  },<br/>  "xss": {<br/>    "rule_set": "xss-v33-stable"<br/>  }<br/>}</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_policy_id"></a> [policy\_id](#output\_policy\_id) | ID de la política de Cloud Armor. |
| <a name="output_policy_name"></a> [policy\_name](#output\_policy\_name) | Nombre de la política de Cloud Armor. |
| <a name="output_policy_self_link"></a> [policy\_self\_link](#output\_policy\_self\_link) | Self-link de la política; va en security\_policy del backend service del balanceador global (sprint 6). |
<!-- END_TF_DOCS -->
