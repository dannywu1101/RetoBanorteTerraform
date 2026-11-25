# ADR 0005 — La clave de la VPN queda en el estado de Terraform

- **Estado:** **aceptada el 2026-11-25 con deuda** (opción 1, aceptar y mitigar; ver "Cierre"). Antes: abierta, la decidía el equipo (Danny, seguridad).
- **Fecha:** 2026-11-09; cierre 2026-11-25

## Contexto

`CLAUDE.md` §5 dice: "nada de secretos en el código ni en el estado". La HA
VPN necesita una clave compartida (PSK) en cada túnel.

- La clave **no** está en el código ni en los tfvars: en la VPN real se lee de
  Secret Manager y en la simulación se genera con `random_password`.
- Pero el recurso `google_compute_vpn_tunnel` del proveedor `google` 6.50 (la
  versión fijada con `~> 6.0`) solo acepta `shared_secret` como atributo
  normal. Revisamos su esquema: **no tiene una variante write-only**, y tampoco
  hay recursos efímeros de Secret Manager en esa versión.

Resultado: la PSK queda guardada en el `terraform.tfstate` de `envs/shared`
(en el túnel, en el data source o en `random_password`).

## Opciones

1. **Aceptar y mitigar (recomendada para este avance).** Guardar el estado solo
   en el bucket remoto de `0-bootstrap`, con versionado, cifrado con CMEK y
   lectura limitada a la cuenta del pipeline y a `gcp-seguridad-admins`. Nunca
   usar backend local con la VPN encendida fuera de pruebas.
2. **Subir el proveedor** a una versión que tenga `shared_secret_wo` (write-only)
   y Terraform `>= 1.11`. No hemos verificado qué versión lo incluye; rompe la
   regla `~> 6.0` de la especificación y exige probar todos los módulos.
3. **Crear los túneles fuera de Terraform.** Viola "nada se crea desde la
   consola"; descartada.

## Riesgo agregado con 0-bootstrap (2026-11-19)

La cuenta de plan del pipeline (`bnt-common-tf-plan`) puede leer todo el bucket
de estado y la puede usar cualquier pull request del repositorio. Con la VPN
real encendida, quien abra un PR podría leer la clave desde el estado. Ver
[ADR 0006](0006-bootstrap-permanente-y-wif.md).

Además, el workflow de apply guarda el plan de prod como artifact entre jobs
(para aplicar exactamente lo aprobado). Ese archivo puede contener la clave en
claro y lo puede descargar cualquiera con acceso de lectura al repo durante 1
día. Ver [ADR 0007](0007-pipeline-sin-github-pro.md).

## Consecuencias

- Mientras no se decida, el código usa la opción 1 y la variable está marcada
  `sensitive` (no se imprime en `plan` ni en logs).
- Es una desviación explícita de `CLAUDE.md` §5 que hay que comunicar a Banorte.

## Cierre (2026-11-25)

Se acepta la **opción 1** (aceptar y mitigar). Esta sección no borra nada de
lo anterior: registra lo que el código hace hoy, revisado en `main` el 25 de
noviembre de 2026. **Análisis del código; no se consultó GCP.**

### Lo que hace el código hoy

| Pieza | Qué hace | Dónde |
|---|---|---|
| Secreto `bnt-common-vpn-psk` | Se crea **vacío**, replicado solo en us-central1 y us-east4, cada réplica con CMEK de `common`. El valor lo carga una persona a mano (deuda del ADR 0008) | `stages/2-security/secrets.tf`, runbook `cargar-secreto-vpn.md` |
| Tres modos de la VPN en `shared` | `none` (sin VPN), `simulation` (`random_password`) y `external` (lee la última versión del secreto con `data.google_secret_manager_secret_version`). No se pueden encender simulación y VPN real a la vez, y la VPN real exige `vpn_shared_secret_id` | `stages/3-networks/envs/shared/vpn.tf`, `vpn-variables.tf` |
| Túneles | `google_compute_vpn_tunnel` recibe `shared_secret`. El proveedor sigue en `~> 6.0` (lock en 6.50.0), así que la limitación del contexto sigue igual | `modules/hybrid-connectivity/main.tf`, `.terraform.lock.hcl` de `shared` |
| Variable sensible | `shared_secret` está marcada `sensitive` | `modules/hybrid-connectivity/variables.tf` |

### Mitigaciones que sí están

| Mitigación | Dónde |
|---|---|
| Estado en el bucket remoto de `0-bootstrap`, cifrado con CMEK (rotación 90 días), con versiones, acceso uniforme a nivel de bucket y `public_access_prevention = "enforced"` | `stages/0-bootstrap/state.tf` |
| Logs de auditoría de acceso a datos (`DATA_READ` y `DATA_WRITE`) para `allServices`, incluido Cloud Storage: queda registrado quién lee el estado | `stages/0-bootstrap/audit.tf` |
| Las cuentas del pipeline no tienen llaves (Workload Identity Federation) | ADR 0006 |
| La clave no está en el código ni en tfvars | Arriba |

### Lo que no se cumple de la opción 1 tal como se escribió

La opción 1 decía "lectura limitada a la cuenta del pipeline y a
`gcp-seguridad-admins`". El código **no** llega a eso:

- La cuenta de **plan** (`bnt-common-tf-plan`) tiene `roles/storage.objectViewer` sobre todo el bucket y corre en cada pull request (`stages/0-bootstrap/iam.tf`). Es el riesgo que ya anotaba "Riesgo agregado con 0-bootstrap" y sigue abierto.
- La cuenta de **apply** tiene `roles/storage.objectAdmin`.
- La persona con `owner` del proyecto también puede leer el estado.
- `gcp-seguridad-admins` no existe: no hay organización ni grupos (ADR 0021), y `state_admin_groups` y `kms_admin_groups` quedan vacíos por defecto.

Es la misma situación que acepta el ADR 0017 para la contraseña de Redis.

### Lo que cambia respecto al texto original

- **El artifact del plan de prod no lleva esta clave.** La clave vive en el
  estado de `3-networks/envs/shared`, y `3-networks/envs/prod` no tiene VPN
  (no hay `shared_secret` ni `vpn` en sus archivos). El workflow Apply solo
  guarda como artifact los planes de las raíces de prod
  (`.github/workflows/apply.yml`). Ese riesgo sigue valiendo para otros
  valores sensibles de prod, no para la PSK.
- **Exposición actual, probablemente latente (inferencia, no medición).**
  Ningún workflow pasa `enable_onprem_simulation`, `onprem_vpn_peer_ips` ni
  `vpn_shared_secret_id`, y en el repo solo hay `terraform.tfvars.example`.
  Con los valores por defecto el modo es `none`, y el plan de `shared` del
  pipeline dice "No changes" (`CLAUDE.md` §2). Si es así, la versión actual del
  estado de `shared` no guarda ninguna PSK.
  **Sin comprobar:** el bucket tiene versiones, así que una versión vieja del
  estado podría guardar la clave de la simulación si alguna vez se aplicó.
  Revisarlo requiere leer el bucket.

### Deuda que queda

| Deuda | Qué la cerraría |
|---|---|
| Quien lea el estado de `shared` lee la PSK cuando la VPN esté encendida, incluida la cuenta de plan desde cualquier PR | Sacar la VPN a una raíz con su propio estado y acceso, o pasar a un proveedor con argumento de solo escritura (sin verificar en qué versión existe; romper `~> 6.0` pide probar todos los módulos) |
| Versiones viejas del estado pueden guardar la clave de una simulación | Revisar las versiones del objeto de `3-networks/shared` en el bucket y borrar las que la tengan |
| Desviación de `CLAUDE.md` §5 sin comunicar a Banorte | Comunicarla junto con la del ADR 0017 |
