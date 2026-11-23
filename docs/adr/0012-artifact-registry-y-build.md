# ADR 0012 — Repositorio de imágenes y pipeline de build que firma

- **Estado:** aceptada; aplicada en el sandbox y probada de punta a punta en dev (`docs/runbooks/prueba-binary-authorization-2026-11-22.md`).
- **Fecha:** 2026-11-22

## Contexto

El ADR 0011 dejó Binary Authorization funcionando, pero con una deuda: nadie
podía firmar. Sin un lugar donde guardar las imágenes ni un proceso que las
firme, en qa y prod no se podría desplegar ninguna imagen propia.

## Decisión

| Pieza | Detalle |
|---|---|
| Repositorio | `bnt-common-images` (módulo `artifact-registry`), Docker, us-central1, CMEK con la llave nueva `common-usc1/ar`, **etiquetas inmutables** |
| Cuenta de build | `bnt-common-build` (0-bootstrap), sin llaves. Workload Identity solo desde `main` y solo para los usuarios de `apply_actors`, igual que la cuenta de apply |
| Permisos de la cuenta de build | Por recurso (2-security): subir al repositorio, usar la llave `image-signing`, adjuntar a la nota y leer el attestor. De proyecto, solo `containeranalysis.occurrences.editor` (registrar la firma) |
| Workflow `Build` | Construye `app/demo`, sube, toma el digest, firma con `sign-and-create` y comprueba que la firma existe |
| Imagen de demostración | `app/demo`: página estática sobre `nginx-unprivileged`. Solo prueba la cadena; no es una aplicación de Banorte |

- **Por qué el repositorio vive en 2-security:** necesita su llave CMEK, que se crea ahí, y es parte de la misma cadena que Binary Authorization. Una raíz nueva sería más limpia, pero obliga a tocar los tres workflows y agrega un job al pipeline.
- **Por qué se firma el digest:** Binary Authorization rechaza las referencias por etiqueta (salió en la prueba del 22 nov).
- **Por qué nadie firma desde un pull request:** la cuenta de build solo se puede usar desde `main`. Una imagen solo se firma si su código ya pasó por revisión.

Variables de GitHub que usa el workflow: `GCP_BUILD_SA` (salida `build_service_account` de 0-bootstrap), `IMAGE_REPOSITORY`, `BINAUTHZ_ATTESTOR` y `BINAUTHZ_KEY_VERSION` (salidas de 2-security).

## Alternativas

- **Cloud Build:** construiría dentro de GCP, pero agrega otro servicio y otra cuenta; GitHub Actions ya es el pipeline del equipo.
- **Firmar con cosign / Sigstore:** estándar abierto, pero Binary Authorization pide attestors; el attestor con KMS ya existe.

## Pendientes y deuda

| Pendiente | Motivo |
|---|---|
| **El pipeline no despliega** | El plano de control de GKE no acepta conexiones de internet (ADR 0009), así que GitHub no puede usar `kubectl`. Hace falta decidir cómo se despliega (runner dentro de la VPC, Cloud Deploy o endpoint DNS con IAM) |
| Escaneo de vulnerabilidades | Google lo cobra por imagen escaneada; no se activó |
| Política de limpieza de imágenes viejas | Con etiquetas inmutables el repositorio solo crece |
| La imagen base no está fijada por digest | `nginx-unprivileged:1.27-alpine` puede cambiar entre corridas |
| Tras rotar la llave de firma hay que actualizar `BINAUTHZ_KEY_VERSION` | Es una variable de GitHub, no la lee de Terraform |
| Un cambio de APIs en 2-security muestra el attestor como "update in-place" | El módulo de Binary Authorization depende de las APIs y relee la llave pública durante el apply; el cambio real es nulo |
| Planear 2-security en local con credenciales de usuario pide proyecto de cuota | La API de Binary Authorization lo exige para leer el permiso del attestor. En local: `USER_PROJECT_OVERRIDE=true GOOGLE_BILLING_PROJECT=<proyecto> terraform plan`. El pipeline no lo necesita |
