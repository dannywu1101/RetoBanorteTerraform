# ADR 0017 — La contraseña de Redis queda en el estado de Terraform

- **Estado:** aceptada. Memorystore se aplicó y se probó en dev el 23 de noviembre de 2026 y se apagó el mismo día (`redis_enabled = false`).
- **Actualización (26 nov 2026):** la contraseña hacia la app (secreto en Secret Manager con CMEK) y el rol de la cuenta de plan con `redis.instances.getAuthString` están en código (PR #120); el rol va en `0-bootstrap` y **no se ha aplicado** (apply local pendiente). Redis sigue apagado; sin probar con Redis encendido.
- **Fecha:** 2026-11-23

## Contexto

`CLAUDE.md` §5 dice: "nada de secretos en el código ni en el estado".

El módulo `memorystore` crea la instancia con `auth_enabled = true`. Con eso,
Google genera una contraseña (`auth_string`) que todo cliente debe presentar.
El proveedor de Terraform la lee como atributo del recurso, así que **queda
escrita en el estado**, igual que la clave de la HA VPN (ADR 0005).

- La contraseña **no** está en el código ni en los tfvars: la genera Google.
- El módulo **no** la expone como salida.
- No hay forma de pedirle al proveedor que no la guarde.

## Decisión

Aceptar la excepción: la contraseña de Redis queda en el estado de la raíz que
cree la instancia (`5-workloads/envs/<entorno>`).

Lo que la protege:

| Control | Detalle |
|---|---|
| Estado cifrado | El bucket de estado usa CMEK con rotación de 90 días (0-bootstrap) |
| Acceso al estado | Solo las cuentas de plan y de apply del pipeline, sin llaves, y quien administre el proyecto. **Las dos leen el estado, así que las dos pueden leer la contraseña** (ver deuda) |
| Red | La instancia solo tiene IP privada, en el rango de Private Service Access de la VPC del entorno; los demás entornos no tienen ruta hasta ella (el peering no es transitivo, ADR 0001) |
| Tránsito | TLS obligatorio (`SERVER_AUTHENTICATION`). Puerto 6378 (comprobado el 23 nov: sin TLS la conexión se rechaza) |
| Sin salidas | La contraseña no aparece en salidas ni en los planes comentados en los pull requests (el proveedor la marca como sensible) |

## Alternativas

| Opción | Por qué no |
|---|---|
| Apagar la autenticación (`auth_enabled = false`) | No habría secreto en el estado, pero cualquier carga de la red del entorno podría leer y escribir en Redis. Es peor |
| Autenticación con IAM en vez de contraseña | La ofrecen Memorystore Cluster y Valkey, que se conectan por Private Service Connect. La red solo tiene Private Service Access; habría que cambiar `3-networks` |
| Crear la instancia fuera de Terraform | Viola "nada se crea desde la consola" |
| Separar la instancia en una raíz con su propio estado y acceso más restringido | Reduce quién lee ese estado, pero suma una raíz y un paso al pipeline. Candidata si Banorte lo exige |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| Quien lea el estado de `5-workloads` lee la contraseña | Es la excepción que este ADR acepta |
| La cuenta de **plan** también puede leer la contraseña | Tiene `roles/storage.objectViewer` sobre el bucket de estado (`0-bootstrap/iam.tf`) y el plan corre en cada pull request. Que `roles/redis.viewer` no incluya `redis.instances.getAuthString` (comprobado en los metadatos del rol) no la protege: la contraseña está en el estado. Cerrarlo pide sacar la instancia a una raíz con su propio estado y acceso |
| **Con la instancia encendida, el plan del CI falla** | Comprobado el 23 nov (workflow Drift, corrida 45280572272): `Error 403: Permission 'redis.instances.getAuthString' denied`. El proveedor pide la contraseña al refrescar y a la cuenta de plan le falta ese permiso (`roles/redis.admin`, de la cuenta de apply, sí lo tiene). Mientras exista una instancia fallan el plan de los pull requests y el drift diario de esa raíz; el Apply no. Para dejar Redis encendido hay que darle ese permiso a la cuenta de plan en `0-bootstrap` (no cambia quién puede leer la contraseña: ya lee el estado). **Atendido en código (25 nov 2026, rama `feat/redis-secreto-app`):** rol propio `bntTerraformPlanRedisAuth` en `0-bootstrap/redis-auth.tf`; falta aplicarlo en local y probarlo con Redis encendido (ver "Contraseña para la aplicación") |
| La aplicación todavía no tiene cómo recibir la contraseña | Falta decidir el camino: copiarla a Secret Manager desde Terraform (seguiría en el estado) o que la aplicación la lea con su propia identidad. Sin eso, Redis se puede probar a mano pero no usar desde la app. **Atendido en código (25 nov 2026):** se eligió copiarla a Secret Manager desde Terraform (ver "Contraseña para la aplicación"); la app demo todavía no usa Redis |
| No rota sola | Rotarla pide recrear la instancia o hacerlo fuera de Terraform |
| Dos secretos en el estado | Con este, ya son la clave de la VPN (ADR 0005) y la contraseña de Redis. Conviene revisarlos juntos si se endurece el acceso al estado |

## Prueba en dev (23 nov 2026)

Medido en el sandbox; la contraseña no se imprimió en ningún momento.

| Qué | Resultado |
|---|---|
| Crear la instancia (workflow Apply, corrida 45279331332) | 4 min 5 s; la corrida completa, 5 min 40 s |
| CMEK en el nivel básico | Funciona, con la llave `redis` de dev |
| Versión | Redis 7.2.4 (`REDIS_7_2`) |
| Sin TLS al puerto 6378 | Conexión rechazada |
| TLS sin contraseña | `NOAUTH Authentication required` |
| TLS con contraseña, desde un pod de dev | `PONG`; `SET` y `GET` correctos |
| Puerto 6379 (sin TLS) | Sin respuesta |

La prueba se hizo a mano desde un pod temporal, que se borró. La aplicación
sigue sin un camino para recibir la contraseña (ver deuda).

## Contraseña para la aplicación (25 nov 2026)

- **Estado:** en código, rama `feat/redis-secreto-app`. **Sin aplicar y sin probar en GCP**: las pruebas son de `terraform test` con proveedor simulado. Redis sigue apagado (`redis_enabled = false`).
- **Decisión del equipo** (no se le preguntó a Banorte): de los dos caminos de la deuda, Terraform copia la contraseña a Secret Manager.

### Qué se agregó

| Pieza | Dónde | Detalle |
|---|---|---|
| Secreto `bnt-<entorno>-app-redis[-sufijo]-auth` | `modules/memorystore` (entrada `auth_secret_kms_key`) | Una réplica, en la región de la instancia, cifrada con la llave `secrets` del entorno (CMEK, regla 4). Solo se crea si `auth_enabled` y hay llave; en dev, solo con `redis_enabled = true` |
| Versión con la contraseña | mismo módulo | Copia `auth_string` por `secret_data_wo` (argumento de solo escritura, Terraform >= 1.11). Si la instancia se recrea, `replace_triggered_by` reemplaza la versión |
| Permiso de lectura | mismo módulo (entrada `auth_secret_accessors`) | `roles/secretmanager.secretAccessor` **solo sobre ese secreto**. En dev, solo para la cuenta `bnt-dev-app` (la de Workload Identity de los pods `app/app`) |
| Salida `redis_auth_secret_id` | `5-workloads/envs/dev` | Solo el nombre del secreto, nunca el valor |
| Rol propio de la cuenta de plan | `0-bootstrap/redis-auth.tf` | `bntTerraformPlanRedisAuth`, con **solo** `redis.instances.getAuthString` (admitido en roles propios según https://docs.cloud.google.com/iam/docs/custom-roles-permissions-support). Archivo aparte para no tocar `plan_sa_roles` |

Comprobado en la documentación y el código del proveedor `hashicorp/google` 6.50.0 (la versión del lockfile):

- `auth_string` existe y es **sensible**: "AUTH String set on the instance. This field will only be populated if auth_enabled is true." ([documentación](https://github.com/hashicorp/terraform-provider-google/blob/v6.50.0/website/docs/r/redis_instance.html.markdown), `Sensitive: true` en [el esquema](https://github.com/hashicorp/terraform-provider-google/blob/v6.50.0/google/services/redis/resource_redis_instance.go)).
- Con `secret_data` el valor de la versión queda en el estado en claro y el código de lectura tiene un camino que lo vuelve a pedir con `:access` (pediría `secretmanager.versions.access` a la cuenta de plan, que no lo tiene; no se comprobó si ese camino corre en la práctica). Con `secret_data_wo` y `secret_data_wo_version` el valor no se guarda y la lectura sale antes de llamar a `:access` ([documentación](https://github.com/hashicorp/terraform-provider-google/blob/v6.50.0/website/docs/r/secret_manager_secret_version.html.markdown), [código](https://github.com/hashicorp/terraform-provider-google/blob/v6.50.0/google/services/secretmanager/resource_secret_manager_secret_version.go)). Por eso se usa `secret_data_wo`.
- Para refrescar el secreto, su versión y su permiso, a la cuenta de plan le basta `roles/secretmanager.viewer`, que ya tiene (incluye `secrets.get`, `secrets.getIamPolicy` y `versions.get`; [roles de Secret Manager](https://docs.cloud.google.com/iam/docs/roles-permissions/secretmanager)).

### Contra (documentada)

- **La contraseña sigue en el estado**, por la instancia (`auth_string`), como dice este ADR y como la clave de la VPN (ADR 0005). La versión del secreto no agrega otra copia (solo escritura).
- La cuenta de plan puede pedir la contraseña a la API con el rol nuevo. No cambia quién la lee: ya la leía del estado.
- La cuenta de la app de dev puede leer la contraseña; es lo que se busca.

### Orden para encender Redis

1. Aplicar `0-bootstrap` **en local**, con el visto bueno del equipo (crea el rol propio y lo da a la cuenta de plan).
2. Fusionar el PR que pone `redis_enabled = true` en dev. Su plan del CI ya no debería fallar con `redis.instances.getAuthString` (sin comprobar).

### Sin probar

- Nada de esto se aplicó: ni el rol de `0-bootstrap` ni el secreto.
- Que el plan del CI y el drift pasen con Redis encendido.
- Que la versión quede con la contraseña correcta y que un pod `app/app` la lea con Workload Identity.
- Que `replace_triggered_by` copie la contraseña nueva al recrear la instancia.
- La aplicación demo **no usa Redis**: falta el cliente que lea el secreto y se conecte con TLS (puerto 6378 y la CA de `redis_server_ca_certs`).
