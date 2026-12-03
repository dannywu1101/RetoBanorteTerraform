# 1-org: carpetas, grupos, permisos, políticas y logs de la organización

> **SIN DESPLEGAR.** El equipo no tiene una organización de GCP (decisiones
> pendientes 2 y 3 de `CLAUDE.md`, sección 7); el sandbox es un proyecto suelto.
> Esta raíz es código probado solo con `terraform test` y un proveedor simulado
> (`mock_provider`): comprueba la **forma** del plan, no que funcione en GCP.
> No está en `TF_ROOTS` ni en ningún workflow.

## Qué crea

| Pieza | Archivo | Recursos |
|---|---|---|
| Carpetas | `folders.tf` | `module.folders`: `bootstrap`, `common`, `dev`, `qa`, `prod` |
| Grupos (si `manage_groups`) | `groups.tf` | 4 `google_cloud_identity_group` y una membresía por integrante |
| Permisos | `iam.tf` | `module.iam_folders` (uno por carpeta) y `module.iam_org` (organización) |
| Políticas | `policies.tf` | `module.org_policies`: 7 políticas en la raíz de la organización |
| Proyecto de logs | `logs.tf` | `module.logs_project` → `bnt-common-logs-01` |
| Llave y bucket de logs | `logs.tf` | `module.logs_kms` (keyring `bnt-common-logs-usc1-kr`, llave `logs`, rotación 90 días) y `module.logs_bucket` (CMEK, retención `log_retention_days`) |
| Sink | `logs.tf` | `google_logging_organization_sink.central` (`include_children = true`) |
| Auditoría | `logs.tf` | `google_organization_iam_audit_config` (`ADMIN_READ`, `DATA_READ`, `DATA_WRITE`, todos los servicios) |

### Políticas (7)

| Regla | Constraint | Origen |
|---|---|---|
| Sin IP pública en VMs | `compute.vmExternalIpAccess` (niega todo) | diseño |
| Sin llaves de cuentas de servicio | `iam.disableServiceAccountKeyCreation` | diseño |
| Solo us-central1 y us-east4 | `gcp.resourceLocations` | diseño |
| Sin red `default` | `compute.skipDefaultNetworkCreation` | diseño |
| Cloud SQL sin IP pública | `sql.restrictPublicIp` | decisión 5 |
| Buckets sin acceso público | `storage.publicAccessPrevention` | decisión 5 |
| Sin subir llaves de cuentas de servicio | `iam.disableServiceAccountKeyUpload` | decisión 5 |

"En prod, dos aprobaciones" no es una política de organización: es un control
del pipeline (ADR 0007).

### Permisos (siempre a grupos, nunca a personas)

| Grupo | Dónde | Roles |
|---|---|---|
| `gcp-org-admins` | carpeta `bootstrap` | `resourcemanager.folderAdmin`, `resourcemanager.projectCreator` |
| `gcp-red-admins` | carpeta `common` | `compute.networkAdmin`, `compute.securityAdmin`, `dns.admin` |
| `gcp-red-admins` | carpetas `dev`, `qa`, `prod` | `compute.networkViewer` |
| `gcp-seguridad-admins` | las cinco carpetas | `cloudkms.admin`, `secretmanager.admin`, `iam.securityReviewer`, `logging.privateLogViewer` |
| `gcp-desarrolladores` | carpeta `dev` | `container.developer`, `run.developer`, `cloudsql.client`, `storage.objectUser`, `logging.viewer`, `monitoring.viewer` |
| `gcp-desarrolladores` | carpetas `qa`, `prod` | `browser`, `container.viewer`, `compute.viewer`, `cloudsql.viewer`, `logging.viewer`, `monitoring.viewer` |
| `gcp-org-admins` | organización | `resourcemanager.organizationAdmin` (ver "Desviaciones") |
| `gcp-seguridad-admins` | organización | `orgpolicy.policyAdmin`, `accesscontextmanager.policyAdmin` (ver "Desviaciones") |
| cuenta de apply del pipeline | organización | los de `pipeline_org_roles` (vacío por defecto) |

## Variables

Sin valor por defecto, con TODO visible (no se asume nada):

| Variable | Qué es | Depende de |
|---|---|---|
| `org_id` | ID numérico de la organización | decisión pendiente 3 |
| `billing_account` | Cuenta de facturación | decisión pendiente 3 |
| `groups_domain` | Dominio de los grupos `gcp-*` | decisión pendiente 4 |
| `group_members` | Integrantes de cada grupo (`{}` si los administra Banorte) | decisión pendiente 4 |
| `cost_center` | Etiqueta `cost_center` | equipo |

Otras: `state_bucket` (bucket de `0-bootstrap`, sin defecto), `manage_groups`
(`true`), `pipeline_org_roles` (`[]`), `log_retention_days` (`30`), `app`
(`org`), `owner` (`gcp-org-admins`), y las del camino seguro (ADR 0028):
`org_policies_enabled` (`true`), `org_policies_excluded` (`[]`),
`existing_org_policies` (`[]`) y `logs_project_sequence` (`1`).

Salidas: `folder_ids`, `group_emails`, `logs_project_id`, `logs_bucket`,
`org_policy_names`, `org_id`.

## Pruebas

```bash
terraform init -backend=false
terraform test        # 20 pruebas, proveedor simulado, sin credenciales
```

Cinco carpetas; siete políticas en la raíz; desarrolladores editan dev y solo
leen qa y prod; red administra solo `common`; seguridad en todas; org-admins
solo en `bootstrap`; ningún permiso a personas; grupos con el dominio dado; sin
grupos si los administra Banorte; sink de toda la organización; bucket con
llave propia; auditoría de acceso a datos; sin políticas si se apagan; sin
`gcp.resourceLocations` si se excluye; importa solo las políticas existentes
que administra; consecutivo del proyecto de logs; y 4 de validación (`org_id`,
`billing_account`, grupo desconocido en `group_members`, exclusión desconocida).

## Desviaciones

Respecto a la sección 6 de `PROPUESTA-1-ORG-4-PROJECTS.md`:

1. **Nombre visible de las carpetas: `bnt-<clave>` (pendiente de decisión del
   dueño).** `modules/folder` exige al menos 3 caracteres y "qa" no pasa. Las
   claves siguen siendo las del diseño (`bootstrap`, `common`, `dev`, `qa`,
   `prod`); el nombre visible es `bnt-bootstrap`, `bnt-common`, `bnt-dev`,
   `bnt-qa` y `bnt-prod`. Alternativa: bajar la regla del módulo a 2 caracteres
   para llamarlas igual que en el diseño.
2. **Siete políticas, no cuatro.** Se agregan las tres de la decisión 5
   (aprobada).
3. **Reparto de los roles de organización (suposición, por confirmar).** La
   propuesta dice que `orgpolicy.policyAdmin`,
   `accesscontextmanager.policyAdmin` y `resourcemanager.organizationAdmin`
   solo se pueden dar a nivel de organización, pero no dice a qué grupo. Aquí:
   `organizationAdmin` a `gcp-org-admins` (arranque) y los dos de políticas a
   `gcp-seguridad-admins` ("llaves, secretos y políticas").
4. **`pipeline_org_roles` vacío por defecto.** La propuesta nombra la variable
   pero no los roles; no se inventan. Con la lista vacía la cuenta de apply no
   recibe nada en la organización y `state_bucket` no se lee.
5. **Filtro del sink.** La propuesta no lo define; se usa el mismo que el sink
   de `6-observability` (auditoría, firewall, flow logs y GKE) para no mandar
   todos los logs de la organización al bucket.
6. **ID de cliente de Cloud Identity.** Los grupos necesitan
   `customers/<id>`; se lee de `data.google_organization` en vez de pedir otra
   variable.

## Qué haría falta para aplicarla

1. **Una organización de GCP** con Cloud Identity o Workspace, y su cuenta de
   facturación (decisiones pendientes 2 y 3).
2. **Quién hace el primer apply.** Una persona de `gcp-org-admins`, en local,
   con permisos dados a mano una sola vez sobre la organización: administrar
   carpetas y proyectos, políticas de organización, IAM de la organización,
   sinks de logs, grupos de Cloud Identity y uso de la cuenta de facturación.
   Esos permisos manuales son una deuda que debe quedar en un ADR
   (punto 5 de la sección 8 de la propuesta). La lista exacta de roles está
   **sin confirmar**. Después, si se quiere que el pipeline la aplique, hay que
   llenar `pipeline_org_roles` y agregar la raíz a `TF_ROOTS`.
3. **Llenar las variables con TODO** (`org_id`, `billing_account`,
   `groups_domain`, `group_members`, `cost_center`) y `state_bucket`.
4. **Orden.** `0-bootstrap` va antes (crea el bucket de estado que usa el
   backend y la cuenta de apply); `1-org` después; `4-projects` consume
   `folder_ids` de esta raíz. Hoy `0-bootstrap` vive en el proyecto sandbox,
   fuera de toda organización: habría que rehacerlo o mover ese proyecto a la
   carpeta `bootstrap`.
5. **Proyecto de cuota.** Las APIs de Cloud Identity y de organización, con
   credenciales de usuario, suelen pedir `USER_PROJECT_OVERRIDE=true` y
   `GOOGLE_BILLING_PROJECT=<proyecto>` (como ya pasa al planear `2-security`).
   Sin confirmar para esta raíz.

### Organización nueva: camino seguro (ADR 0028)

- **Nombres cotejados el 2 dic 2026** con la documentación oficial: las 7
  constraints ([lista](https://docs.cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints))
  y los 23 roles de `iam.tf` ([roles](https://docs.cloud.google.com/iam/docs/roles-permissions))
  existen con esa ortografía. No hubo que corregir ninguno.
- **No hay modo de prueba** para estas 7: GCP rechaza `dry_run_spec` con
  constraints heredadas ([dry-run](https://docs.cloud.google.com/resource-manager/docs/organization-policy/dry-run-policy)).
  En su lugar:
  - `org_policies_enabled = false`: el primer apply no crea ninguna política.
  - `org_policies_excluded`: deja fuera las que se indiquen (alcance mínimo).
  - `existing_org_policies`: importa las que la organización ya trae. Una
    organización nueva trae forzadas, entre otras, `iam.disableServiceAccountKeyUpload`
    e `iam.allowedPolicyMemberDomains` ([secure by default](https://docs.cloud.google.com/resource-manager/docs/secure-by-default-organizations));
    crear la primera otra vez daría 409.
  - `logs_project_sequence`: cambia el ID `bnt-common-logs-<nn>` si está tomado.
- **Ninguna de las 7 bloquea el camino de arranque** del repo: no hay llaves de
  cuentas de servicio (Workload Identity Federation), no hay VMs con IP pública
  (GKE con nodos privados, LLM sin IP pública), Cloud SQL es privado y los
  buckets no son públicos. `gcp.resourceLocations` "no afecta" a los recursos
  globales según la [documentación](https://docs.cloud.google.com/resource-manager/docs/organization-policy/defining-locations);
  si una creación falla por ubicación, exclúyela.
- **El riesgo de quedarse fuera no viene de estas 7** sino de
  `iam.allowedPolicyMemberDomains` (secure by default): bloquea dar permisos a
  cuentas `@gmail.com`. El equipo debe usar cuentas del dominio nuevo.

### Sin confirmar contra GCP

- **Que GCP acepte cada política y cada permiso** al aplicar: los nombres
  existen, pero `mock_provider` no los valida.
- **`gcp.resourceLocations` y los buckets `_Default` de Cloud Logging:** la
  documentación dice que los recursos globales no se afectan; no se ha visto
  crear un proyecto con la política activa.
- **`storage.publicAccessPrevention` y `sql.restrictPublicIp`** a nivel de
  organización pueden chocar con recursos que ya existan al mover proyectos
  dentro de la organización.
- **Orden de creación del bucket:** el agente de Cloud Storage del proyecto de
  logs se lee con un `data` que espera al proyecto; no se ha visto correr.
- **ID del proyecto `bnt-common-logs-01`:** los ID son globales y puede estar
  tomado.
- **Grupos:** crear grupos con Terraform necesita la API de Cloud Identity y un
  rol de administrador de grupos; si Banorte no lo permite, `manage_groups = false`.
- **`roles/resourcemanager.organizationAdmin` permanente para
  `gcp-org-admins`:** `CLAUDE.md` dice "solo el arranque inicial, una sola
  vez"; quitarlo después del arranque no está modelado.
- **checkov:** lo que evalúa es código estático; no sustituye a Security
  Command Center, que necesita organización.
