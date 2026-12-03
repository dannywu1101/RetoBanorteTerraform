# ADR 0028 — Organización de prueba nueva: proyecto semilla nuevo, orden de etapas y excepciones a mano

- **Estado:** propuesta del equipo del 2 de diciembre de 2026; sin respuesta de Banorte. **Nada de esto se ha aplicado.** Escrita antes de tener la organización.
- **Fecha:** 2026-12-02
- **Reemplaza en parte:** el "sin desplegar" del ADR 0021 deja de ser definitivo si la organización existe.

## Contexto

El equipo va a conseguir una organización de GCP de prueba: comprar un
dominio, darse de alta en Cloud Identity Free y verificar el dominio con un
registro TXT. Con ella quiere pasar dos criterios:

- (a) despliegue limpio de las etapas 0 a 5 en la organización de prueba en
  menos de 90 minutos, y un segundo plan sin cambios;
- (b) Security Command Center sin hallazgos críticos ni altos.

El ADR 0021 y el runbook `aplicar-org-y-proyectos.md` dejaron abiertos: los
nombres de constraints y roles sin cotejar, las políticas forzadas desde el
primer apply sin modo de prueba, el orden circular `0-bootstrap` ↔ `1-org` y
la migración del sandbox, sin diseñar.

Hechos cotejados el 2 dic 2026 en la documentación oficial (no en GCP):

1. Las 7 constraints de `1-org` existen y son heredadas
   ([lista](https://docs.cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints)).
   Los roles de `1-org` y `4-projects` existen con esa ortografía
   ([roles](https://docs.cloud.google.com/iam/docs/roles-permissions)).
   No hubo que corregir ningún nombre.
2. **`dry_run_spec` solo se acepta con constraints personalizadas,
   administradas (`*.managed.*`) y cuatro heredadas**; con las 7 de `1-org`
   la API devuelve error
   ([dry-run](https://docs.cloud.google.com/resource-manager/docs/organization-policy/dry-run-policy)).
   El `dry_run` de `modules/org-policies` habría fallado al aplicar.
3. Una organización creada después de mayo de 2024 ya trae políticas forzadas
   ("secure by default"), entre ellas `iam.disableServiceAccountKeyUpload`,
   `iam.managed.disableServiceAccountKeyCreation`,
   `iam.allowedPolicyMemberDomains` (solo el dominio propio) y
   `storage.uniformBucketLevelAccess`
   ([secure by default](https://docs.cloud.google.com/resource-manager/docs/secure-by-default-organizations)).
   Crear una política que ya existe devuelve 409 (visto en foros, no en la
   documentación).
4. `iam.allowedPolicyMemberDomains` impide dar permisos a cuentas `@gmail.com`
   dentro de la organización. Permite cuentas de servicio y pools de
   Workload Identity de proyectos de la organización
   ([restricting domains](https://docs.cloud.google.com/resource-manager/docs/organization-policy/restricting-domains)).
5. `gcp.resourceLocations` "no afecta" a los recursos globales
   ([locations](https://docs.cloud.google.com/resource-manager/docs/organization-policy/defining-locations)).
6. Cloud Identity y Access Context Manager con credenciales de usuario piden
   proyecto de cuota (`user_project_override` y `billing_project`) o
   devuelven 403 (registry del proveedor `google`).
7. Security Command Center **Standard** se activa en la consola con
   `roles/securitycenter.admin`; es gratis; el primer análisis completo tarda
   "hasta 24 horas"; las activaciones nuevas de Standard **no incluyen
   Security Health Analytics**
   ([activar](https://docs.cloud.google.com/security-command-center/docs/activate-standard-tier),
   [niveles](https://docs.cloud.google.com/security-command-center/docs/service-tiers)).

## Decisión

1. **Organización nueva y vacía; el sandbox no se migra.** El sandbox, su
   pipeline, `TF_ROOTS` y las variables de GitHub no cambian. La migración
   sigue sin diseñar (runbook, sección 3.4).
2. **Proyecto semilla nuevo, creado a mano con `gcloud` en la raíz de la
   organización**, con la cuenta de facturación ligada. `0-bootstrap` no crea
   proyectos (ADR 0006); es la misma excepción que en el sandbox. El proyecto
   semilla **no** se mueve a la carpeta `bootstrap` (deuda).
3. **Orden, todo en local con credenciales de usuario y desde un clon limpio
   del repositorio** (el `backend.tf` de `0-bootstrap` apunta al bucket del
   sandbox):

   | Paso | Raíz | Dónde vive lo que crea |
   |---|---|---|
   | 1 | `0-bootstrap` con estado local (`backend_override.tf`), luego `init -migrate-state` al bucket nuevo | proyecto semilla |
   | 2 | `1-org` | organización, carpetas, proyecto `bnt-common-logs-<nn>` |
   | 3 | `4-projects` con `attach_shared_vpc = false` y perímetro en dry-run | proyectos `bnt-{dev,qa,prod}-app-<nn>` (vacíos) |
   | 4 | `2-security` | proyecto semilla |
   | 5 | `3-networks/shared` y `3-networks/dev` en modo `sandbox` | proyecto semilla |
   | 6 | `6-observability` | proyecto semilla |
   | 7 | `5-workloads/dev` | proyecto semilla |

   **Desviación:** las etapas 2, 3, 5 y 6 caen en el proyecto semilla, no en
   los proyectos de `4-projects`. `5-workloads` no consume `project_ids` y el
   modo `landing_zone` necesita proyectos host que nadie crea (runbook 3.2).
   qa y prod de las etapas 3 y 5 quedan fuera de la corrida cronometrada.
4. **Políticas sin modo de prueba; camino seguro con tres variables de
   `1-org`:** `org_policies_enabled` (apagar todas),
   `org_policies_excluded` (alcance mínimo) y `existing_org_policies`
   (importar las que la organización ya trae, en vez de un 409). Más
   `logs_project_sequence` por si el ID está tomado. `modules/org-policies`
   rechaza en el plan `dry_run = true` con constraints que no lo admiten.
   Ninguna de las 7 bloquea el camino de arranque: no hay llaves de cuentas de
   servicio, ni VMs con IP pública, ni Cloud SQL público, ni buckets públicos.
5. **`compute.skipDefaultNetworkCreation` se fuerza a mano antes de crear el
   proyecto semilla**, para que no nazca la red `default` con reglas abiertas
   a internet (lo que en el sandbox obligó al ADR 0016). `1-org` la importa
   después con `existing_org_policies`.
6. **Grupos: `manage_groups = false`.** Los cuatro grupos
   (`gcp-org-admins`, `gcp-red-admins`, `gcp-seguridad-admins`,
   `gcp-desarrolladores`) se crean en la consola de administración **antes**
   de aplicar `1-org`: `iam.tf` da permisos a los cuatro y un permiso a un
   grupo que no existe falla. Sus integrantes son cuentas del dominio nuevo,
   no `@gmail.com`. Crear los grupos con Terraform (`manage_groups = true`)
   también es posible, pero pide el alcance `cloud-identity.groups` en las
   credenciales y proyecto de cuota; se deja como alternativa.
7. **Quién aplica:** el superadministrador del dominio nuevo, con roles dados a
   mano una sola vez en la organización: Organization Administrator (lo recibe
   al crearse la organización), Organization Policy Administrator, Folder
   Admin, Logs Configuration Writer, Access Context Manager Admin, Security
   Center Admin; y Billing Account User en la cuenta de facturación (lo da su
   dueño actual).
8. **Medición del criterio (a):** cronómetro desde el `apply` de
   `0-bootstrap` hasta el último `apply`; después, `plan -detailed-exitcode`
   en cada raíz (salida 0 = sin cambios). Se registra tal cual, incluido lo que
   no salga en 0.

## Excepciones a "nada a mano" (regla 6)

Todas en la organización de prueba, ninguna en Terraform:

| # | Qué | Por qué no hay otra forma |
|---|---|---|
| 1 | Compra del dominio, alta en Cloud Identity Free, registro TXT, aceptar los términos de la consola | Crean la organización: no hay API antes de que exista |
| 2 | Cuentas de usuario del dominio para el equipo | Cloud Identity; las contraseñas las pone cada persona |
| 3 | Roles de la persona que aplica (punto 7) y Billing Account User | Alguien tiene que poder hacer el primer apply |
| 4 | `compute.skipDefaultNetworkCreation` forzada antes del proyecto semilla | Evita la red `default`; luego la administra `1-org` |
| 5 | Proyecto semilla, su facturación y las APIs base | `0-bootstrap` no crea proyectos (ADR 0006) |
| 6 | Los cuatro grupos y sus integrantes | `manage_groups = false` |
| 7 | Activar Security Command Center Standard | La activación es un flujo de la consola |

## Alternativas descartadas

- **Migrar el sandbox a la organización.** Sin diseño, cambia de proyecto las
  VPC y las llaves de KMS no se mueven (runbook 3.4). No cabe en horas.
- **Modo de prueba con las constraints administradas (`*.managed.*`).** Tienen
  otra forma de parámetros, sin cotejar; tres de las 7 no tienen equivalente
  administrado. Se puede hacer después, por PR.
- **Que `0-bootstrap` cree el proyecto semilla.** Rompe el ADR 0006 y el
  estado del sandbox.

## Consecuencias

- Los proyectos de `4-projects` existen pero quedan vacíos.
- El pipeline sigue apuntando al sandbox; la organización de prueba no tiene
  drift diario. La cuenta de plan no lee la organización (runbook, sección 8).
- Security Command Center Standard sin Security Health Analytics y con hasta
  24 h para el primer análisis: un "0 críticos, 0 altos" medido pocas horas
  después de activarlo no prueba que no haya hallazgos. Se registra la hora de
  activación junto a la de la medición.
- `gcp.resourceLocations` puede bloquear algo global que la documentación no
  menciona; si pasa, se excluye con `org_policies_excluded` y se anota.
