# Runbook — aplicar 0-bootstrap, mover el estado al bucket y encender el pipeline

**Cuándo:** una sola vez.
**Quién:** una persona con rol de owner en el proyecto semilla, con sus credenciales.
**Duración:** unos 25 minutos.

El estado de Terraform hoy vive en archivos `terraform.tfstate` en la
computadora de quien aplicó. Este runbook lo mueve a un bucket cifrado con
versionado y después enciende el pipeline de GitHub Actions.

> En los comandos, `PROYECTO` es el ID del proyecto sandbox y `BUCKET` es la
> salida `state_bucket` del paso 1. Todos se corren desde `gcp-datacenter/`,
> en la rama `main` ya con el pipeline mergeado.

> ⚠️ **Mientras no termines el paso 5, `shared` y `dev` no se pueden usar en
> local**: su `backend.tf` ya apunta al bucket y Terraform pedirá migrar.

## 0. Credenciales

```bash
gcloud auth application-default login
```

## 1. Aplicar 0-bootstrap (estado local)

```bash
terraform -chdir=stages/0-bootstrap init
```

```bash
terraform -chdir=stages/0-bootstrap apply -var="project_id=PROYECTO" -var="cost_center=tec-reto"
```

Guarda el nombre del bucket en una variable de la terminal para los pasos siguientes:

```bash
BUCKET=$(terraform -chdir=stages/0-bootstrap output -raw state_bucket); echo "$BUCKET"
```

## 2. Respaldar los estados locales (antes de mover nada)

```bash
mkdir -p ~/Desktop/respaldo-tfstate
```

```bash
cp stages/0-bootstrap/terraform.tfstate ~/Desktop/respaldo-tfstate/0-bootstrap.tfstate
```

```bash
cp stages/3-networks/envs/shared/terraform.tfstate ~/Desktop/respaldo-tfstate/shared.tfstate
```

```bash
cp stages/3-networks/envs/dev/terraform.tfstate ~/Desktop/respaldo-tfstate/dev.tfstate
```

El respaldo queda **fuera del repositorio** a propósito: un estado puede
contener secretos (ADR 0005). Bórralo cuando el paso 6 salga bien.

## 3. Mover el estado de 0-bootstrap a su propio bucket

1. En `stages/0-bootstrap/`, borra `backend.tf` y copia `backend.tf.example` como `backend.tf`.
2. Cambia `TODO-salida-state_bucket` por el valor de `BUCKET`.
3. Migra y responde `yes` cuando pregunte si copiar el estado existente:

```bash
terraform -chdir=stages/0-bootstrap init -migrate-state
```

Ese `backend.tf` con el nombre del bucket sí se sube al repo (no es secreto).

## 4. Mover `shared`

El `backend.tf` de `shared`, `dev`, `qa` y `prod` ya apunta a gcs; solo falta
decirle el bucket. Usa **`-migrate-state`, NUNCA `-reconfigure`**:
`-reconfigure` empieza con un estado vacío y el siguiente plan querría
recrear los 12 recursos del hub.

```bash
terraform -chdir=stages/3-networks/envs/shared init -migrate-state -backend-config="bucket=$BUCKET"
```

## 5. Mover `dev`

Primero `shared` (paso 4), después `dev`: dev lee el estado de shared.

```bash
terraform -chdir=stages/3-networks/envs/dev init -migrate-state -backend-config="bucket=$BUCKET"
```

Desde ahora dev necesita `state_bucket` para leer shared desde el bucket.
Ponlo en `stages/3-networks/envs/dev/terraform.tfvars` (no se sube al repo):

```bash
echo "state_bucket = \"$BUCKET\"" >> stages/3-networks/envs/dev/terraform.tfvars
```

## 6. Comprobar

Los dos deben responder **"No changes"**:

```bash
terraform -chdir=stages/3-networks/envs/shared plan -var="hub_project_id=PROYECTO" -var="cost_center=tec-reto"
```

```bash
terraform -chdir=stages/3-networks/envs/dev plan -var="cost_center=tec-reto"
```

Lista lo que quedó en el bucket:

```bash
gcloud storage ls -r "gs://$BUCKET"
```

Deben aparecer `0-bootstrap/`, `3-networks/shared/` y `3-networks/dev/`, cada uno con `default.tfstate`.

## 7. Limpiar

Solo si el paso 6 salió bien:

```bash
rm stages/0-bootstrap/terraform.tfstate* stages/3-networks/envs/shared/terraform.tfstate* stages/3-networks/envs/dev/terraform.tfstate*
```

Y borra `~/Desktop/respaldo-tfstate`.

## 8. Configurar las variables del pipeline en GitHub

Ninguna es secreta: son nombres e IDs. Los valores salen de 0-bootstrap.

```bash
gh variable set TF_STATE_BUCKET --body "$BUCKET"
```

```bash
gh variable set GCP_WIF_PROVIDER --body "$(terraform -chdir=stages/0-bootstrap output -raw workload_identity_provider)"
```

```bash
gh variable set GCP_PLAN_SA --body "$(terraform -chdir=stages/0-bootstrap output -raw plan_service_account)"
```

```bash
gh variable set GCP_APPLY_SA --body "$(terraform -chdir=stages/0-bootstrap output -raw apply_service_account)"
```

```bash
gh variable set GCP_PROJECT_ID --body "PROYECTO"
```

```bash
gh variable set COST_CENTER --body "tec-reto"
```

Quiénes aprueban prod (usuarios de GitHub separados por coma; se necesitan 2 y
quien hizo el merge no puede aprobar):

```bash
gh variable set PROD_APPROVERS --body "dannywu1101,gmonmarr,mcardenas3"
```

Qué entornos maneja el pipeline. Empieza solo con los que ya existen; agregar
`qa` o `prod` hace que el siguiente merge los **cree** (y cuestan dinero):

```bash
gh variable set TF_ROOTS --body '["security","shared","dev","workloads-dev"]'
```

## 9. Encender el pipeline

```bash
gh variable set PIPELINE_ENABLED --body "true"
```

Pruébalo sin cambiar nada: corre el workflow de drift a mano y revisa que
termine en verde ("Sin drift"):

```bash
gh workflow run drift.yml
```

```bash
gh run watch
```

Si falla con `rejected by the attribute condition`, revisa que
`github_repository_id` y `github_repository_owner_id` de 0-bootstrap coincidan
con `gh api repos/<dueño>/<repo> -q '.owner.id, .id'`. Si falla con un error
de permisos (403), a la cuenta de plan le falta un permiso de lectura: agrégalo
a `plan_sa_roles` o al rol propio `bntTerraformPlanReader` (ADR 0006).

Para apagar el pipeline en cualquier momento:

```bash
gh variable set PIPELINE_ENABLED --body "false"
```

## Si algo sale mal

- **El primer `apply` falla con "Permission denied on Cloud KMS key" al crear el bucket:** el permiso del service agent de Storage sobre la llave se acaba de crear y IAM tarda en propagarse. Espera 1 a 2 minutos y vuelve a correr el mismo `apply`; retoma donde se quedó.
- **Un `plan` muestra cambios después de migrar:** no apliques. Restaura el respaldo del paso 2 en su carpeta, cambia temporalmente `backend.tf` por `terraform { backend "local" {} }` y corre `terraform init -migrate-state` para regresar.
- **Error de permisos sobre el bucket:** el bucket se cifra con KMS; revisa que exista el permiso `storage_agent` sobre la llave (`terraform -chdir=stages/0-bootstrap state list`).
- **Se borró un estado del bucket:** el bucket tiene versionado. Lista versiones con `gcloud storage ls -a "gs://$BUCKET/3-networks/dev/"` y restaura la anterior.
- **El pipeline de apply se queda esperando aprobación:** se necesitan 2 aprobaciones de la lista `PROD_APPROVERS` sin contar a quien hizo el merge. Si nadie aprueba en 6 horas, el despliegue a prod se cancela solo (hasta el 24 nov 2026 eran 60 minutos).
