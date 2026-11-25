# Runbook — acceso de emergencia a prod (break-glass)

> **NUNCA EJECUTADO.** Ningún paso de este runbook se ha ensayado contra GCP.
> Decisión y opciones: [ADR 0024](../adr/0024-acceso-de-emergencia-a-prod.md).

**Cuándo:** solo con un incidente activo en prod que no se puede resolver a
tiempo con un pull request (criterios en el ADR 0024, "Cuándo es una
emergencia"). Un simulacro de DR **no** es una emergencia.
**Quién:** autorizan dos integrantes (uno, el ingeniero de seguridad o la
persona con `owner`); ejecuta una persona.
**Duración máxima del acceso:** 4 h (el RTO). Si hace falta más, se renueva
con otra autorización en el mismo issue.

> En los comandos, `PROYECTO` es el ID del proyecto, `USUARIO@DOMINIO` la
> cuenta de la persona que atiende y `FIN` la hora de caducidad en UTC
> (formato `2026-11-25T18:00:00Z`), `BUCKET` el bucket de estado (salida
> `state_bucket` de 0-bootstrap), `INSTANCIA` el nombre de Cloud SQL de prod
> (lleva sufijo si se usó `PROD_SQL_NAME_SUFFIX`) y `NUMERO` el número del
> issue. No pegues el ID del proyecto ni correos en
> el issue: el repo los trata como datos privados. Se corre desde
> `gcp-datacenter/`.

## Dependencias que hoy no están en `main`

| Pieza | Dónde está | Si no está fusionada |
|---|---|---|
| Variable `PROD_DNS_ENDPOINT` (abre el endpoint DNS de prod por el pipeline) | PR #107, apilado sobre el #99. Los dos abiertos | Abrir el endpoint es un PR que cambia `dns_endpoint_external_access` en el código, o un apply local (paso 3, camino A) |
| Imagen firmada del Cloud SQL Auth Proxy en `bnt-common-images` | PR #106, apilado sobre el #102. Los dos abiertos | No hay imagen del proxy que Binary Authorization admita en prod (paso 4) |

prod suele estar **destruido** en el sandbox. Si no existe, no hay nada a qué
entrar: el camino es levantarlo con el workflow Apply o el runbook de
conmutación a DR.

## 1. Abrir el registro (antes de tocar nada)

1. Abre un issue en GitHub con el título `Break-glass prod: <resumen corto>` y
   escribe:
   - qué falla y desde cuándo;
   - por qué no se puede esperar un PR;
   - qué opción se usa (C, B o A del ADR 0024) y quién ejecuta;
   - hasta qué hora (`FIN`) dura el acceso;
   - lo que se piensa hacer, en pasos.
2. Los dos que autorizan comentan `autorizo`. Si solo hay una persona
   disponible, lo anota en el issue y sigue; los demás revisan en menos de 24 h.
3. Durante el incidente, cada comando que cambie algo se copia al issue (sin
   ID del proyecto, correos, contraseñas ni tokens).

## 2. ¿Se arregla con código? (opción C)

Si el arreglo es un cambio de Terraform o de manifiestos, **no se entra**:

1. PR con el arreglo. Para las cargas de prod, el arreglo durable es un
   digest nuevo en `gitops_package_digest`
   (`stages/5-workloads/envs/prod/variables.tf`, ADR 0014). Un cambio a mano
   sobre un objeto gestionado por Config Sync se revierte en segundos.
2. Merge y workflow Apply. Las dos aprobaciones de prod las dan quienes
   autorizaron.
3. Ve al paso 5.

Si hace falta entrar (diagnóstico, una acción que no se puede expresar en
código, o el pipeline no funciona), sigue con el paso 3.

## 3. Abrir el camino y dar la identidad

### 3.1 Red: endpoint DNS del clúster de prod

Con el PR #107 fusionado y el pipeline disponible:

1. Confirma que la variable de repo `TF_ROOTS` incluye `"prod"` y
   `"workloads-prod"`. **Normalmente no los incluye** (hoy:
   `security`, `observability`, `shared`, `dev`, `workloads-dev`), y entonces el
   Apply termina en verde **sin tocar prod** (`apply.yml`: cada job de prod
   comprueba `TF_ROOTS`). Si faltan, agrégalos y anota en el issue el valor
   anterior para restaurarlo en el paso 5.
2. Confirma que `PROD_SQL_NAME_SUFFIX` tiene el sufijo con que se creó el
   Cloud SQL de prod que está arriba. Un sufijo equivocado da un plan que
   **cambia el nombre de Cloud SQL de prod** (lo recrea): si el plan muestra
   eso, no apruebes.
3. En el repo, variable `PROD_DNS_ENDPOINT = true`.
4. Lanza el workflow Apply en `main`. La etapa de cómputo de prod pedirá su
   aprobación (dos personas, distintas de quien lanza; ADR 0007). Antes de
   aprobar, revisa que el plan solo cambie `allow_external_traffic`.

Con el PR #107 fusionado pero **sin pipeline** (GitHub caído o el workflow
roto): **camino A, solo la persona con `owner`**, excepción a "nada se aplica a
mano en prod", como el ADR 0016:

```bash
terraform -chdir=stages/5-workloads/envs/prod init -backend-config="bucket=BUCKET"
```

```bash
terraform -chdir=stages/5-workloads/envs/prod plan -out=breakglass.tfplan -var="dns_endpoint_external_access=true"
```

Antes, exporta las mismas variables que el bloque `env:` de
`.github/workflows/apply.yml` (solo los nombres aquí; los valores son los de
las variables del repo): `TF_VAR_project_id`, `TF_VAR_hub_project_id`,
`TF_VAR_cost_center`, `TF_VAR_state_bucket`, `TF_VAR_notification_email` y
`TF_VAR_sql_name_suffix`. Si falta `TF_VAR_sql_name_suffix` o no es el de la
instancia que está arriba, el plan cambia el nombre de Cloud SQL de prod: no
lo apliques.

Revisa que el plan **solo** cambie `allow_external_traffic` en el clúster (o
los clústeres) y aplica ese plan. La misma revisión vale si se aplica en local
la rama del PR #107: va apilada sobre el #99 y trae más cambios (el clúster de
DR), que no deben entrar en una emergencia. **Sin el PR #107** la variable no existe en
la raíz de prod: no hay camino de red sin cambiar código, y el cambio mínimo es
el del PR #107 (con pipeline, por PR; sin pipeline, la persona con `owner`
aplica esa rama en local y lo anota en el issue). Borra `breakglass.tfplan` al terminar: un plan
guardado puede tener valores sensibles en claro (ADR 0005 y 0007).

Mientras el endpoint esté abierto, `bnt-common-deploy` también puede conectar
(deuda del PR #107).

### 3.2 Identidad (opción B: persona que no tiene `owner`)

La persona con `owner` otorga a quien atiende **solo** los roles que hacen
falta, con caducidad. Ejemplo para diagnosticar GKE (`roles/container.viewer`
incluye `container.clusters.connect`):

```bash
gcloud projects add-iam-policy-binding PROYECTO \
  --member="user:USUARIO@DOMINIO" \
  --role="roles/container.viewer" \
  --condition='expression=request.time < timestamp("FIN"),title=breakglass,description=issue NUMERO'
```

| Necesidad | Rol |
|---|---|
| Ver el clúster y conectarse por el endpoint DNS | `roles/container.viewer` |
| Cambiar objetos del clúster (solo si lo autorizado lo pide) | `roles/container.developer` |
| Leer logs | `roles/logging.viewer` |
| Entrar a Cloud SQL con su identidad | `roles/cloudsql.instanceUser` y `roles/cloudsql.client` (paso 4) |

Reglas:

- **Nunca** `owner`, `editor` ni `viewer`: no admiten condición.
- Una asignación con condición no le quita nada a quien ya tiene un rol sin
  condición. Si quien atiende es la persona con `owner`, este paso no aplica
  (camino A).
- Al caducar, la condición ya no se cumple. La documentación consultada no
  dice que la asignación se borre sola: se quita explícitamente (paso 5).

### 3.3 Conectarse al clúster

```bash
gcloud container clusters get-credentials bnt-prod-app-gke --region us-central1 --project PROYECTO --dns-endpoint
```

(El clúster de DR, si existe: `bnt-prod-app-gke-dr` en `us-east4`.)

## 4. Entrar a Cloud SQL de prod (solo si hace falta)

Cloud SQL de prod tiene solo IP privada, pide certificado de cliente
(`TRUSTED_CLIENT_CERTIFICATE_REQUIRED`) y login IAM. Hace falta todo esto:

1. **Usuario de base de datos** para la persona (queda fuera de Terraform):

```bash
gcloud sql users create USUARIO@DOMINIO --instance=INSTANCIA --type=cloud_iam_user --project=PROYECTO
```

2. Los roles `roles/cloudsql.instanceUser` y `roles/cloudsql.client` con
   condición (paso 3.2).
3. **Privilegios en la base**: un usuario IAM nuevo no tiene ninguno; hay que
   darlos con `GRANT` desde un usuario que ya los tenga. Da lo mínimo
   (lectura, si es diagnóstico).
4. **Camino de red y certificado**: un pod temporal en el clúster de prod con
   el Cloud SQL Auth Proxy. Binary Authorization en prod solo admite imágenes
   firmadas: usa la copia firmada del proxy (PR #106). Sin ella, la única
   forma sería la etiqueta de emergencia de Binary Authorization
   (`image-policy.k8s.io/break-glass: "true"`), que deja un evento en Cloud
   Audit Logs; **no está probada en este clúster Autopilot** y requiere su
   propia autorización en el issue.

No uses la contraseña del usuario `postgres` para esto: el PR #108 la plantea
solo para el simulacro.

## 5. Cerrar

Antes de `FIN`, o en cuanto se resuelva:

1. Quita cada asignación temporal (una por rol), con la misma condición con
   que se dio:

```bash
gcloud projects remove-iam-policy-binding PROYECTO \
  --member="user:USUARIO@DOMINIO" \
  --role="roles/container.viewer" \
  --condition='expression=request.time < timestamp("FIN"),title=breakglass,description=issue NUMERO'
```

2. Si se creó el usuario de Cloud SQL, revoca sus `GRANT` y bórralo:

```bash
gcloud sql users delete USUARIO@DOMINIO --instance=INSTANCIA --project=PROYECTO
```

3. Borra el pod temporal del proxy, si se creó.
4. Cierra el endpoint: borra `PROD_DNS_ENDPOINT` (o ponla en `false`) y corre
   el workflow Apply con `"prod"` y `"workloads-prod"` todavía en `TF_ROOTS`.
   Si se abrió con apply local, se cierra igual por el pipeline, para que la
   última versión del estado la escriba el pipeline. Después restaura
   `TF_ROOTS` al valor anotado en el issue.
5. Si se usó la opción A, borra `~/.kube/config` del contexto de prod en la
   máquina de quien entró.

## 6. Reconciliar con Terraform

`terraform plan` con "No changes" **no basta**: `google_project_iam_member` y
`google_sql_user` no son autoritativos, así que una asignación o un usuario de
más no aparecen en el plan.

1. `terraform plan` en `3-networks/prod` y `5-workloads/prod`: debe decir
   "No changes". Los workflows CI y Drift también filtran por `TF_ROOTS`
   (`ci.yml`, `drift.yml`): si ya restauraste `TF_ROOTS`, no planean prod.
   Corre el Drift a mano **antes** de restaurarlo, o corre el plan en local
   (solo lectura, con `-lock=false` y las variables del paso 3.1). Si no, o se revierte el cambio por un
   PR, o un PR lo refleja en el código.
2. Si en el incidente se hizo un cambio que se queda, **un PR lo lleva al
   código** antes de cerrar el issue.
3. Corre `scripts/inventario-activos.sh` y confirma que en "permisos fuera
   del estado" no queda la cuenta de quien atendió (no está probado que el
   script muestre una asignación con condición: revísalo también con
   `gcloud projects get-iam-policy PROYECTO`).
4. Lista los usuarios de Cloud SQL de prod y confirma que solo están los de
   Terraform (cuentas de servicio):

```bash
gcloud sql users list --instance=INSTANCIA --project=PROYECTO
```

5. Revisa los logs de auditoría de actividad de administración (siempre se
   escriben) entre la apertura y el cierre: cambios de IAM, del clúster y de
   Cloud SQL. Anota en el issue lo que se encontró.
6. Escribe en el issue: qué pasó, qué se hizo, cuánto duró el acceso, qué
   quedó en código y qué se aprendió. Ciérralo.

## Lo que no está ensayado

Todo. En particular: el binding con condición, abrir el endpoint con
`PROD_DNS_ENDPOINT`, conectar por el endpoint DNS de prod, el usuario IAM de
persona en Cloud SQL, la etiqueta de emergencia de Binary Authorization en
Autopilot y que el inventario detecte la asignación temporal. El primer
ensayo debería ser en dev, con un binding con condición a una cuenta de
prueba.
