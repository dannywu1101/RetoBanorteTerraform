# ADR 0005 — La clave de la VPN queda en el estado de Terraform

- **Estado:** **abierta, la decide el equipo** (Danny, seguridad).
- **Fecha:** 2026-11-09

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
