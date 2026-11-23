# Prueba de Binary Authorization en dev — 22 de noviembre de 2026

Evidencia de que el clúster `bnt-dev-app-gke` evalúa la firma de las imágenes
(ADR 0011). dev está en modo auditoría (`DRYRUN`): la imagen sin firma corre,
pero queda registrada como rechazada.

## Resultado

| Dato | Valor |
|---|---|
| Imagen desplegada | `docker.io/library/nginx:1.27` (pública, sin firma) |
| Pod | `default/binauthz-prueba`, llegó a `Running` |
| Entrada de auditoría | `2026-11-23T01:05:02Z`, log `cloudaudit.googleapis.com/activity`, método `io.k8s.core.v1.pods.create` |
| Etiqueta `imagepolicywebhook.image-policy.k8s.io/dry-run` | `true` |
| Veredicto registrado | `denied by attestor projects/<proyecto>/attestors/bnt-common-build-attestor` |

En un clúster con la regla por defecto (qa, prod) ese mismo pod habría sido
rechazado en lugar de solo registrado.

**Ojo:** el motivo exacto fue `Expected digest with sha256 scheme, but got tag`.
Binary Authorization exige que la imagen se refiera por digest
(`imagen@sha256:…`), no por etiqueta. El pipeline de build tendrá que
desplegar por digest además de firmar.

## Cómo se hizo

El plano de control de dev no acepta a nadie desde internet (ADR 0009). Para
la prueba se abrió solo a una IP `/32` con Terraform y se volvió a cerrar:

1. `terraform apply -var='master_authorized_cidrs=["<ip>/32"]'` en `stages/5-workloads/envs/dev` (23 s).
2. `gcloud container clusters get-credentials bnt-dev-app-gke --region us-central1`
3. `kubectl run binauthz-prueba --image=docker.io/library/nginx:1.27 --restart=Never`
4. Consulta del log:

   ```bash
   gcloud logging read 'resource.type="k8s_cluster" AND resource.labels.cluster_name="bnt-dev-app-gke" AND labels."imagepolicywebhook.image-policy.k8s.io/dry-run"="true"' --limit 5
   ```

5. `kubectl delete pod binauthz-prueba`
6. `terraform apply` sin la variable (14 s). Plan posterior: "No changes"; el clúster quedó con 0 redes autorizadas.

La variable `master_authorized_cidrs` de la raíz de dev solo acepta IP
individuales (`/32`) y nunca se deja en un tfvars.

## Segunda prueba: imagen firmada contra imagen sin firma

Mismo día, ya con el workflow Build funcionando (ADR 0012). Se desplegaron dos
imágenes del repositorio `bnt-common-images`, las dos **por digest**:

| Pod | Imagen | ¿Firmada? | Resultado | Auditoría |
|---|---|---|---|---|
| `demo-firmada` | `demo@sha256:198b2dc6…` (corrida 3 del Build) | Sí | `Running`; sirvió su página en el puerto 8080 | Sin etiqueta `dry-run` ni veredicto: **admitida** |
| `demo-sin-firma` | `demo@sha256:d5baa42d…` (corrida 1, falló al firmar) | No | `Running` (dev solo audita) | `dry-run = true`, `denied by attestor`: *No attestations found that were valid and signed by a key trusted by the attestor* |

Entradas del `2026-11-23T03:38:57Z` y `03:38:58Z`. Es la prueba de la cadena
completa: el pipeline construye y firma, y el clúster distingue lo firmado de
lo que no lo está. El procedimiento fue el mismo (abrir a una IP `/32`, probar,
cerrar); al terminar, 0 redes autorizadas y plan "No changes".

## No se probó

- El bloqueo real (`ENFORCE`): prod no está desplegado. En prod, `demo-sin-firma` habría sido rechazado.
