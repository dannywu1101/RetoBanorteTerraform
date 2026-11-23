# ADR 0011 — Binary Authorization: solo imágenes firmadas en GKE

- **Estado:** aceptada; **aplicada en el sandbox** (22 nov 2026): `0-bootstrap`, `2-security` y `5-workloads/dev`. El clúster de dev aplica la política en modo auditoría. prod no está desplegado.
- **Fecha:** 2026-11-22

## Contexto

§3.5 de CLAUDE.md pide que la aplicación corra "solo imágenes firmadas". El
ADR 0009 lo dejó pendiente y suprimió `CKV_GCP_66` en checkov.

## Decisión

Módulo `modules/binary-authorization`, llamado desde `stages/2-security`:

| Pieza | Detalle |
|---|---|
| Llave de firma | `image-signing` en el keyring `bnt-common-sec-usc1-kr`, asimétrica (`EC_SIGN_P256_SHA256`), con `prevent_destroy` |
| Nota y attestor | `bnt-common-build-attestor`: guarda y verifica las firmas con la llave pública |
| Política del proyecto | Regla por defecto: exigir firma y **bloquear**. Imágenes de sistema de Google exentas (GKE las necesita) |
| Excepción | `us-central1.bnt-dev-app-gke` en `DRYRUN`: deja pasar y lo registra en auditoría |
| Clústeres | `modules/gke` activa `PROJECT_SINGLETON_POLICY_ENFORCE`; se quita la supresión `CKV_GCP_66` |
| Pipeline | apply: `binaryauthorization.attestorsAdmin`, `binaryauthorization.policyEditor`, `containeranalysis.admin`, `cloudkms.publicKeyViewer`. plan: sus equivalentes de lectura |

- **Por qué en 2-security:** la política es una sola por proyecto y la llave es permanente, igual que las demás llaves.
- **Por qué dev en DRYRUN:** aún no existe quien construya y firme imágenes. Con bloqueo, en dev no se podría desplegar ninguna imagen propia. qa y prod usan la regla por defecto.

## Alternativas

- **Política por entorno en 5-workloads:** no se puede en sandbox; los tres entornos comparten proyecto y solo hay una política.
- **Bloquear también en dev:** descartado hasta que exista el pipeline de build.
- **Verificación continua (CV) con políticas de plataforma:** más flexible, pero solo audita; no bloquea el despliegue.

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| **Nadie puede firmar todavía** (`image_signers` vacío, con TODO) | No hay pipeline de build ni repositorio de Artifact Registry; el desarrollo de aplicaciones está fuera de alcance. En prod, una imagen propia sin firma será rechazada |
| **La llave de firma no rota sola** (`CKV_GCP_43` suprimido en esa llave) | Cloud KMS no rota llaves asimétricas. Se rota por pull request cambiando `binauthz_key_versions` (`docs/runbooks/rotar-llave-firma.md`). El runbook no se ha ensayado de punta a punta |
| Desactivar la versión 1 de la llave es manual | La crea KMS junto con la llave y Terraform no la administra; es un `gcloud` de una sola vez en la primera rotación |
| Desplegar por digest (`imagen@sha256:…`) | Binary Authorization rechaza las referencias por etiqueta; salió en la prueba del 22 nov (`docs/runbooks/prueba-binary-authorization-2026-11-22.md`) |
| Pasar dev a `ENFORCE` | Cuando exista quien firme, quitar la entrada de `binauthz_cluster_rules` |

## Orden de aplicación

1. ✅ `0-bootstrap` (a mano): da los roles nuevos a las cuentas del pipeline (8 permisos).
2. ✅ `2-security`: APIs, llave, attestor y política (6 recursos; plan posterior "No changes").
3. ✅ `5-workloads/dev` (9 min, plan posterior "No changes"; prod se aplica cuando se levante): `5-workloads`: activa Binary Authorization en el clúster (cambio en sitio, no lo recrea).
