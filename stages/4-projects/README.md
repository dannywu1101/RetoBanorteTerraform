# 4-projects: proyectos de servicio y perímetro de prod

> **SIN DESPLEGAR.** Esta etapa es código y pruebas. No se ha aplicado nunca y
> no está en `TF_ROOTS` ni en ningún workflow.

## Qué crea

| Pieza | Recursos |
|---|---|
| Proyectos | `module.projects` (`modules/project`, `for_each` sobre `var.projects`): `bnt-dev-app-01`, `bnt-qa-app-01` y `bnt-prod-app-01`, cada uno en la carpeta de su entorno, sin red `default`, con la cuenta de servicio por defecto deshabilitada y protegido contra borrado (`deletion_policy = PREVENT`) |
| APIs | Las de `var.apis` en cada proyecto: la unión de `stages/0-bootstrap/apis.tf` y `stages/2-security/apis.tf` (21) |
| Shared VPC | Adjunto de cada proyecto al proyecto host de `3-networks/<entorno>`; se apaga por proyecto con `attach_shared_vpc = false` |
| Perímetro de prod | `module.vpc_sc[0]` (`modules/vpc-sc`): `bnt_prod_perimeter` solo con el número del proyecto de prod, en dry-run por defecto; deja entrar a las cuentas de plan y apply del pipeline |

Etiquetas de cada proyecto: `env` (el entorno), `app = workloads`,
`owner = gcp-desarrolladores`, `cost_center` (variable) y `managed_by = terraform`.

## Por qué está sin desplegar

- No hay organización de GCP: sin ella no existen carpetas, ni política de
  acceso, ni perímetro. El sandbox es un solo proyecto suelto.
- Depende de `1-org` (carpetas y `org_id`), que tampoco está aplicada.
- No hay cuenta de facturación confirmada (CLAUDE.md, sección 7, punto 3).

Por eso se prueba solo con `terraform test` y proveedor simulado
(`mock_provider`): las pruebas comprueban la forma del plan, no que GCP lo acepte.

## De dónde lee

| Estado (prefijo en el bucket) | Qué usa |
|---|---|
| `1-org` | `folder_ids` (claves `dev`, `qa`, `prod`) y `org_id` |
| `0-bootstrap` | `plan_service_account` y `apply_service_account` (entrada al perímetro) |
| `3-networks/<entorno>` | `project_id` (proyecto host de la Shared VPC); solo si `attach_shared_vpc = true` |

## Variables

| Variable | Defecto | Notas |
|---|---|---|
| `state_bucket` | sin defecto | salida `state_bucket` de `0-bootstrap` |
| `billing_account` | sin defecto | **TODO(Banorte)**; formato `XXXXXX-XXXXXX-XXXXXX` |
| `cost_center` | sin defecto | **TODO(equipo)** |
| `projects` | dev, qa y prod | alias => `folder_key`, `function` (`app`), `sequence` (`1`), `attach_shared_vpc` (`true`) |
| `apis` | 21 APIs | unión de `0-bootstrap` y `2-security` |
| `vpc_sc_enabled` | `true` | `false` = sin perímetro |
| `vpc_sc_dry_run` | `true` | `false` = el perímetro bloquea |
| `access_policy_id` | `null` | `null` = el módulo crea la política de la organización |

Salidas: `project_ids`, `project_numbers`, `perimeter_name`, `vpc_sc_dry_run`.

## Pruebas

```bash
terraform init -backend=false
terraform test
```

10 bloques `run` en `tests/projects.tftest.hcl`: las 9 de la propuesta (un
proyecto por entorno; cada uno en su carpeta; APIs; etiquetas; adjunto al host;
solo prod en el perímetro; dry-run por defecto; sin perímetro si se apaga; falla
con facturación inválida) y una más para el interruptor de Shared VPC.

## Qué haría falta para aplicarla

1. **Organización y `1-org` aplicada.** Sus salidas `folder_ids` y `org_id`
   deben estar en el bucket con el prefijo `1-org`.
2. **Cuenta de facturación** real y permiso para asociarle proyectos
   (`roles/billing.user` sobre la cuenta).
3. **Permisos de quien aplica** (persona o `bnt-common-tf-apply`): crear
   proyectos en las carpetas (`roles/resourcemanager.projectCreator`), habilitar
   APIs, administrar Shared VPC (`roles/compute.xpnAdmin`, a nivel de carpeta u
   organización) y, a nivel de organización, `roles/accesscontextmanager.policyAdmin`.
   Hoy la cuenta del pipeline no tiene ninguno de estos. Nombres de roles sin
   confirmar contra GCP.
4. **Resolver el orden circular con `3-networks`** (propuesta, punto 8.2):
   `3-networks` va antes que `4-projects`, pero la red necesita un proyecto donde
   vivir y hoy nadie crea los proyectos host. Además esta etapa lee el estado de
   `3-networks/<entorno>`, que para qa y prod no existe. Mientras no se decida
   quién crea los proyectos host, hay dos salidas: aplicar con
   `attach_shared_vpc = false` (no se lee la red) y encenderlo después, o crear
   antes los hosts. El adjunto además exige que el host tenga Shared VPC
   habilitada (`shared_vpc_host_enabled` de `3-networks`, solo en modo
   `landing_zone`); esta etapa no lo comprueba.
5. **Los ID pueden estar tomados.** Los ID de proyecto son únicos en todo GCP:
   `bnt-prod-app-01` puede existir ya en otra organización. Si pasa, se cambia
   `sequence` o `function` en `var.projects`.
6. **Meterla al pipeline** (`TF_ROOTS`, workflows) y decidir qué hace
   `5-workloads` con las salidas `project_ids`: hoy despliega en el proyecto de
   la red, no en estos.

### Qué protege el perímetro (y qué no)

VPC Service Controls protege las **APIs de Google** de los proyectos de prod
(Cloud SQL, Storage, Redis, Filestore, Secret Manager): impide que se llamen
desde fuera del perímetro. **No filtra el tráfico del balanceador interno** ni
el tráfico entre VMs o pods; eso lo hace el firewall. La frase "del paso 3 al 5
todo queda dentro del perímetro" de CLAUDE.md no es exacta.

En dry-run el perímetro no bloquea nada: solo registra lo que bloquearía. Pasar
a `vpc_sc_dry_run = false` es una decisión aparte, después de revisar esos registros.

## Desviaciones respecto a la propuesta

- **El interruptor de Shared VPC va dentro de `projects`** (`attach_shared_vpc`,
  por proyecto, `true` por defecto): la lista de variables aprobada no incluye
  una variable propia para él.
- **`app` y `owner` son fijos** (`workloads`, `gcp-desarrolladores`): no están en
  la lista de variables de esta etapa.
- **APIs:** la propuesta menciona `file`, `logging` y `monitoring`, pero ni
  `0-bootstrap` ni `2-security` las habilitan hoy; no se agregaron. La lista es
  la unión exacta de esos dos archivos (21).
- **Lo que se usa de `0-bootstrap`:** la propuesta no lo dice. Se usan las
  cuentas de plan y de apply como identidades que pueden entrar al perímetro.
- **`projects` solo admite `dev`, `qa` y `prod`** como `folder_key`.
- **10 pruebas, no 9:** una extra para el interruptor de Shared VPC.
- Varias pruebas afirman sobre los valores que la raíz le pasa a los módulos
  (`local.project_settings`, `local.perimeter_project_numbers`): los módulos no
  publican carpeta, etiquetas, host ni contenido del perímetro, y eso ya lo
  cubren sus propias pruebas.

## Sin confirmar contra GCP

- Los nombres de las 21 APIs en un proyecto nuevo, y que basten para lo que
  `5-workloads` despliega.
- Que `anthosconfigmanagement.googleapis.com` y `gkehub.googleapis.com` se
  puedan habilitar en un proyecto sin más requisitos.
- **Confirmado en la documentación (2 dic 2026):** con credenciales de usuario,
  Access Context Manager pide proyecto de cuota (`USER_PROJECT_OVERRIDE=true` y
  `GOOGLE_BILLING_PROJECT=<proyecto>`) o devuelve 403 (registry del proveedor,
  `access_context_manager_access_policy`).
- `RESTRICTED-SERVICES`, los cinco servicios restringidos y los comodines `*`
  de la regla de entrada se cotejaron con la documentación (ver
  `modules/vpc-sc/main.tf`); falta verlos en un apply real.
- Los roles que nombra este README (`roles/billing.user`,
  `roles/compute.xpnAdmin`, `roles/accesscontextmanager.policyAdmin`,
  `roles/resourcemanager.projectCreator`) existen (cotejado el 2 dic 2026,
  https://docs.cloud.google.com/iam/docs/roles-permissions). `billing.user` se
  da sobre la cuenta de facturación, no en una carpeta.
- Que las cuentas del pipeline, que viven fuera del perímetro, puedan aplicar
  en prod con esa regla de entrada cuando el perímetro bloquee.
- Que deshabilitar la cuenta por defecto de Compute Engine funcione en el mismo
  apply que crea el proyecto.
- El formato de `org_id` que publique `1-org` (se acepta con o sin `organizations/`).
