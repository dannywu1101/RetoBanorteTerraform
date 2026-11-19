# ADR 0006 — Bootstrap permanente con Workload Identity Federation

- **Estado:** aceptada.
- **Fecha:** 2026-11-19

## Contexto

Las etapas de Terraform necesitan un lugar compartido para su estado y una
identidad para el pipeline de GitHub Actions. Reglas que aplican:

- **Regla 2:** ninguna llave JSON de cuenta de servicio.
- **Regla 4:** datos cifrados con llaves propias (CMEK).
- **Sección 3.6:** `dev` se aplica en automático, `prod` con 2 revisores; nada se aplica a mano.

No hay organización de GCP (pendiente 3), así que la etapa no puede crear el
proyecto semilla: usa uno existente.

## Decisión

`stages/0-bootstrap` crea, en el proyecto semilla:

| Recurso | Por qué |
|---|---|
| APIs declaradas como código | Las que se habían habilitado a mano con `gcloud` quedan bajo Terraform |
| Llave KMS con rotación de 90 días | Cifra el estado (regla 4) |
| Bucket de estado con versionado y sin acceso público | Estado compartido y recuperable; el backend gcs aporta el bloqueo |
| Cuenta `bnt-common-tf-plan` (solo lectura) | `terraform plan` en pull requests |
| Cuenta `bnt-common-tf-apply` | `terraform apply`, solo desde `main` |
| Pool y proveedor WIF para GitHub | Autenticación sin llaves |
| Logs de auditoría de acceso a datos de Storage | Quién leyó el estado (CIS 2.1) |

Detalles de seguridad:

- El proveedor WIF **solo acepta tokens del repositorio por su ID numérico (`1451926069`, dueño `163672449`) y solo de dos eventos**: push a `main` o pull request. El repo usa el formato *immutable subject* de GitHub (`repo:dueño@ID/repo@ID:...`), que no cambia si se renombra el repo o el usuario; checkov no lo reconoce, así que `CKV_GCP_125` se suprime con justificación. Los workflows no usan *environments* de GitHub (no existen en el plan gratuito, ver [ADR 0007](0007-pipeline-sin-github-pro.md)); si se agregan, su `sub` cambia y hay que ampliar la condición.
- La cuenta de apply se liga a `usuario@refs/heads/main` para cada usuario de `apply_actors`: solo los tokens de `main` disparados por el equipo la obtienen. Un pull request desde otra rama solo obtiene la cuenta de plan.
- Ninguna cuenta tiene roles básicos (`owner`, `editor`, `viewer`); una validación lo impide. La cuenta de plan usa `compute.viewer`, `dns.reader`, `secretmanager.viewer` y el rol propio `bntTerraformPlanReader` (6 permisos de solo lectura de Private Service Access, que ningún rol predefinido de lectura cubre sin dar todo `roles/viewer`).
- La cuenta de plan solo lee el estado; el workflow de PR corre `terraform plan -lock=false`.
- Los permisos humanos van a grupos (`state_admin_groups`, `kms_admin_groups`), vacíos hasta que existan los grupos `gcp-*`.

## Roles para 2-security y 5-workloads (2026-11-19)

Para que el pipeline aplique todas las etapas, la cuenta de apply recibió roles de KMS, Secret Manager, Service Usage, GKE, Cloud SQL, Storage y cuentas de servicio, y la de plan los equivalentes de lectura.

- `roles/resourcemanager.projectIamAdmin` va **con condición de IAM** (`modifiedGrantsByRole`): solo puede otorgar o quitar los 7 roles que usa 5-workloads; nunca owner, editor ni roles de IAM.
- `iam.serviceAccountAdmin` e `iam.serviceAccountUser` a nivel proyecto son necesarios para crear las cuentas de la app y de los nodos y que GKE actúe como ellas. checkov los marca (`CKV_GCP_41`, `CKV_GCP_49`); se suprimen con este motivo. **Riesgo aceptado:** la cuenta de apply podría actuar como cualquier cuenta del proyecto; lo mitiga que solo la usan los miembros del equipo desde `main`.

## Esta etapa no se destruye

- Las llaves KMS **no se pueden borrar** en GCP: `destroy` solo las desactiva y un nuevo `apply` falla porque el nombre ya existe.
- Un pool de WIF borrado queda bloqueado **30 días** y su nombre no se puede reusar.
- El bucket guarda el estado de todas las etapas.

Por eso la llave y el bucket tienen `prevent_destroy`, y en las demos **solo se
destruye la red**, nunca 0-bootstrap.

## Alternativas descartadas

| Opción | Por qué no |
|---|---|
| Llave JSON guardada como secreto de GitHub | Viola la regla 2; una llave filtrada da acceso permanente |
| Una sola cuenta para plan y apply | Un pull request de cualquier rama podría modificar la infraestructura |
| Bucket con la llave por defecto de Google | Viola la regla 4 |
| Bucket aparte para los access logs (CKV_GCP_62) | Duplica los audit logs de acceso a datos y necesitaría su propio CMEK |

## Consecuencias

- El estado sale de las computadoras del equipo (ver [runbook](../runbooks/migrar-estado.md)).
- El estado de 3-networks, que contendrá la clave de la VPN real, queda cifrado con CMEK y con acceso auditado. **No queda restringido del todo:** la cuenta de plan puede leer todo el bucket y cualquier autor de un pull request puede usar esa cuenta. Con una VPN real, quien abra un PR podría leer la clave. Es un riesgo abierto del [ADR 0005](0005-secreto-vpn-en-estado.md); una mitigación posible es separar el estado de la VPN en un prefijo que la cuenta de plan no pueda leer.
- **"Apply solo desde `main`" depende de la protección de la rama `main` en GitHub** (revisiones obligatorias, sin push directo). Esa protección es un ajuste de GitHub, no de Terraform: **deuda manual pendiente** según la regla 6 de CLAUDE.md, hasta que se configure con código o se documente su configuración.
- **La condición de WIF solo acepta push a `main` y pull requests.** El CI debe usar el disparador `pull_request`; un push a cualquier otra rama no puede autenticarse. Como el plan gratuito de GitHub no tiene *environments*, los 2 revisores de prod se resolvieron con otra aprobación ([ADR 0007](0007-pipeline-sin-github-pro.md)). Si después se usan environments, el `sub` cambia a `repo:<repo>:environment:<nombre>` y habrá que ampliar la condición.
- Los roles del pipeline crecerán con cada etapa (KMS en 2-security, GKE y Cloud SQL en 5-workloads); cada rol nuevo se agrega a `apply_sa_roles` con un comentario de por qué.
- Validado en la primera corrida real (2026-11-19): el drift de `shared` y `dev` pasa con la cuenta de plan. Dos ajustes salieron de esa corrida: la condición de WIF con *immutable subject* y el rol propio para PSA. Sigue pendiente leer el valor del secreto de la VPN real, que `secretmanager.viewer` no da.
- En landing zone, el proyecto semilla debería crearse aquí mismo con la organización y la cuenta de facturación (pendiente 3).
