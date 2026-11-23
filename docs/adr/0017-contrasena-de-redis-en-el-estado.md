# ADR 0017 — La contraseña de Redis queda en el estado de Terraform

- **Estado:** aceptada. Memorystore está conectado en dev con el interruptor apagado (`redis_enabled = false`); todavía no se ha aplicado.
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
| Tránsito | TLS obligatorio (`SERVER_AUTHENTICATION`). Se espera el puerto 6378; sin comprobar hasta aplicar |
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
| Los planes del CI podrían fallar con la instancia encendida | Si el proveedor pide la contraseña al refrescar, a la cuenta de plan le falta `redis.instances.getAuthString` (`roles/redis.admin`, de la cuenta de apply, sí lo tiene). Mientras el interruptor esté apagado en `main` no ocurre. **No confirmado en una corrida real** |
| La aplicación todavía no tiene cómo recibir la contraseña | Falta decidir el camino: copiarla a Secret Manager desde Terraform (seguiría en el estado) o que la aplicación la lea con su propia identidad. Sin eso, Redis se puede probar a mano pero no usar desde la app |
| No rota sola | Rotarla pide recrear la instancia o hacerlo fuera de Terraform |
| Dos secretos en el estado | Con este, ya son la clave de la VPN (ADR 0005) y la contraseña de Redis. Conviene revisarlos juntos si se endurece el acceso al estado |
