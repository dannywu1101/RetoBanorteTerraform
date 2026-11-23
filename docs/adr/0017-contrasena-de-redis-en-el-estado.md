# ADR 0017 — La contraseña de Redis queda en el estado de Terraform

- **Estado:** aceptada. Memorystore se aplicó y se probó en dev el 23 de noviembre de 2026 y se apagó el mismo día (`redis_enabled = false`).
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
| **Con la instancia encendida, el plan del CI falla** | Comprobado el 23 nov (workflow Drift, corrida 45280572272): `Error 403: Permission 'redis.instances.getAuthString' denied`. El proveedor pide la contraseña al refrescar y a la cuenta de plan le falta ese permiso (`roles/redis.admin`, de la cuenta de apply, sí lo tiene). Mientras exista una instancia fallan el plan de los pull requests y el drift diario de esa raíz; el Apply no. Para dejar Redis encendido hay que darle ese permiso a la cuenta de plan en `0-bootstrap` (no cambia quién puede leer la contraseña: ya lee el estado) |
| La aplicación todavía no tiene cómo recibir la contraseña | Falta decidir el camino: copiarla a Secret Manager desde Terraform (seguiría en el estado) o que la aplicación la lea con su propia identidad. Sin eso, Redis se puede probar a mano pero no usar desde la app |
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
