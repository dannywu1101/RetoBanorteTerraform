# Runbook — rotar la llave de firma de imágenes

La llave `image-signing` (keyring `bnt-common-sec-usc1-kr`) firma las imágenes
que Binary Authorization deja correr en GKE (ADR 0011). Es asimétrica y **Cloud
KMS no la rota sola**: se rota a mano con este procedimiento.

- **Cuándo:** cada 90 días (misma regla que las demás llaves), o de inmediato si se sospecha que alguien pudo firmar sin permiso.
- **Quién:** `gcp-seguridad-admins`. Los cambios van por pull request, como todo.
- **Duración:** dos pull requests y el tiempo de volver a firmar las imágenes.

> ⚠️ **No ensayado de punta a punta.** Los pasos de Terraform (1 y 3) están
> cubiertos por pruebas del módulo; los de firma (paso 2) no se han ejecutado
> porque todavía no hay quien firme (`image_signers` vacío).

## Idea

El attestor puede aceptar varias versiones de la llave a la vez. La rotación
pasa por un periodo en el que acepta **la vieja y la nueva**, para que nada
deje de correr mientras se vuelve a firmar:

```
[1]  →  [1, 2]  →  [2]
```

La lista vive en `stages/2-security/binauthz.tf`, en `binauthz_key_versions`.
En los ejemplos, `V` es la versión actual y `N = V + 1` la nueva.

## Antes de empezar

Comprueba qué acepta hoy el attestor:

```bash
terraform -chdir=stages/2-security output binauthz_trusted_key_versions
```

Comprueba que nadie creó versiones a mano (la más alta debe ser `V`):

```bash
gcloud kms keys versions list --key=image-signing --keyring=bnt-common-sec-usc1-kr --location=us-central1 --project=PROYECTO
```

Si hay una versión mayor que `V`, detente: Terraform pediría `N` y KMS
asignaría otro número. El apply fallaría con el mensaje "KMS asignó un número
de versión distinto".

## 1. Aceptar la versión nueva (PR 1)

En `stages/2-security/binauthz.tf`:

```hcl
binauthz_key_versions = [V, N]
```

El plan del pull request debe mostrar exactamente:

- `google_kms_crypto_key_version.extra["N"]` — se crea.
- `google_binary_authorization_attestor.this` — se actualiza (una llave pública más).

Fusiona. El pipeline lo aplica. Desde aquí valen las firmas de las dos versiones.

## 2. Volver a firmar con la versión nueva

Lista las imágenes que están corriendo (necesitas acceso a `kubectl`; en dev se
abre temporalmente con `master_authorized_cidrs`, ver
`prueba-binary-authorization-2026-11-22.md`):

```bash
kubectl get pods -A -o jsonpath='{range .items[*]}{range .spec.containers[*]}{.image}{"\n"}{end}{end}' | sort -u
```

Firma cada imagen propia **por digest** con la versión `N`:

```bash
gcloud beta container binauthz attestations sign-and-create --project=PROYECTO --artifact-url="IMAGEN@sha256:DIGEST" --attestor=bnt-common-build-attestor --attestor-project=PROYECTO --keyversion-project=PROYECTO --keyversion-location=us-central1 --keyversion-keyring=bnt-common-sec-usc1-kr --keyversion-key=image-signing --keyversion=N
```

Haz que el pipeline de build firme con la versión `N`: actualiza la variable de
GitHub `BINAUTHZ_KEY_VERSION` con la salida `binauthz_signing_key_version` de
2-security.

Comprueba que cada imagen tiene ya una firma de la versión `N`:

```bash
gcloud container binauthz attestations list --attestor=bnt-common-build-attestor --attestor-project=PROYECTO
```

**No sigas al paso 3 hasta que todas las imágenes en uso tengan firma de `N`.**
En un clúster con bloqueo (qa, prod), una imagen que solo tenga firma de `V`
dejará de arrancar en cuanto se retire `V`.

## 3. Retirar la versión vieja (PR 2)

```hcl
binauthz_key_versions = [N]
```

El plan debe mostrar que el attestor pierde una llave pública. Además:

- Si `V` es 2 o mayor: `google_kms_crypto_key_version.extra["V"]` se destruye. KMS la deja programada para borrarse; durante ese plazo se puede restaurar.
- Si `V` es 1: no aparece ningún recurso de KMS, porque la versión 1 la creó KMS junto con la llave y Terraform no la administra. Sigue al paso 4.

Fusiona y deja que el pipeline lo aplique.

## 4. Solo la primera vez: desactivar la versión 1

Único paso manual del procedimiento (deuda anotada en el ADR 0011):

```bash
gcloud kms keys versions disable 1 --key=image-signing --keyring=bnt-common-sec-usc1-kr --location=us-central1 --project=PROYECTO
```

## 5. Comprobar

```bash
terraform -chdir=stages/2-security plan
```

Debe decir "No changes". Después, despliega una imagen firmada con `N` y
confirma que arranca; en dev revisa además que no aparezcan entradas nuevas de
`dry-run` para esa imagen en el log de auditoría.

## Si la llave está comprometida

No hay periodo de convivencia: quien tenga la llave vieja puede seguir firmando.

1. Un solo pull request con `binauthz_key_versions = [N]` (crea `N` y retira `V` a la vez).
2. Desactiva `V` de inmediato (paso 4 si es la 1; si no, ya lo hizo Terraform).
3. Vuelve a firmar con `N`. Mientras tanto, en qa y prod **no arrancará ningún pod nuevo** de imágenes propias; los que ya corren no se detienen.
4. Revisa en el log de auditoría qué se desplegó con firmas de `V` desde la fecha de la sospecha.

## Si algo sale mal

| Síntoma | Qué hacer |
|---|---|
| El apply falla con "KMS asignó un número de versión distinto" | Alguien creó una versión a mano. Ajusta la lista al número real o destruye la versión sobrante, y vuelve a aplicar |
| Pods rechazados después del paso 3 | Falta la firma de `N` en esa imagen. Fírmala (paso 2). Para ganar tiempo, vuelve a `[V, N]` por pull request si `V` aún no fue destruida |
| Se retiró `V` por error | Si era 2 o mayor, restáurala con `gcloud kms keys versions restore` dentro del plazo y vuelve a `[V, N]` |
