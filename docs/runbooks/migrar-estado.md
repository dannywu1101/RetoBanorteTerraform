# Runbook — aplicar 0-bootstrap y mover el estado al bucket

**Cuándo:** una sola vez, al crear 0-bootstrap.
**Quién:** una persona con rol de owner en el proyecto semilla, con sus credenciales.
**Duración:** unos 15 minutos.

El estado de Terraform hoy vive en archivos `terraform.tfstate` en la
computadora de quien aplicó. Este runbook lo mueve a un bucket cifrado con
versionado, para que el pipeline y el resto del equipo puedan usarlo.

> En los comandos, `PROYECTO` es el ID del proyecto sandbox y `BUCKET` es la
> salida `state_bucket` del paso 1.

## 0. Credenciales

```bash
gcloud auth application-default login
```

## 1. Aplicar 0-bootstrap (estado local)

Desde `gcp-datacenter/`:

```bash
terraform -chdir=stages/0-bootstrap init
```

```bash
terraform -chdir=stages/0-bootstrap apply -var="project_id=PROYECTO" -var="cost_center=tec-reto"
```

Anota el nombre del bucket:

```bash
terraform -chdir=stages/0-bootstrap output -raw state_bucket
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
2. Cambia `TODO-salida-state_bucket` por `BUCKET`.
3. Migra:

```bash
terraform -chdir=stages/0-bootstrap init -migrate-state
```

Responde `yes` cuando pregunte si copiar el estado existente.

## 4. Mover `shared`

1. En `stages/3-networks/envs/shared/`, borra `backend.tf`, copia `backend.tf.example` como `backend.tf` y pon `BUCKET`.
2. Migra:

```bash
terraform -chdir=stages/3-networks/envs/shared init -migrate-state
```

## 5. Mover `dev` (y luego qa y prod, si existen)

1. Igual que `shared`, en `stages/3-networks/envs/dev/`.
2. Agrega `state_bucket = "BUCKET"` en `envs/dev/terraform.tfvars` (o pásalo con `-var`), para que dev lea el estado de shared desde el bucket y no del disco.
3. Migra:

```bash
terraform -chdir=stages/3-networks/envs/dev init -migrate-state
```

## 6. Comprobar

Los dos deben responder **"No changes"**:

```bash
terraform -chdir=stages/3-networks/envs/shared plan -var="hub_project_id=PROYECTO" -var="cost_center=tec-reto"
```

```bash
terraform -chdir=stages/3-networks/envs/dev plan -var="cost_center=tec-reto" -var="state_bucket=BUCKET"
```

Lista lo que quedó en el bucket:

```bash
gcloud storage ls -r gs://BUCKET
```

Deben aparecer `0-bootstrap/`, `3-networks/shared/` y `3-networks/dev/`, cada uno con `default.tfstate`.

## 7. Limpiar

Solo si el paso 6 salió bien:

```bash
rm stages/0-bootstrap/terraform.tfstate* stages/3-networks/envs/shared/terraform.tfstate* stages/3-networks/envs/dev/terraform.tfstate*
```

Y borra `~/Desktop/respaldo-tfstate`.

## Si algo sale mal

- **El primer `apply` falla con "Permission denied on Cloud KMS key" al crear el bucket:** el permiso del service agent de Storage sobre la llave se acaba de crear y IAM tarda en propagarse. Espera 1 a 2 minutos y vuelve a correr el mismo `apply`; retoma donde se quedó.
- **Un `plan` muestra cambios después de migrar:** no apliques. Restaura el respaldo del paso 2 en su carpeta, vuelve a poner `backend "local" {}` en `backend.tf` y corre `terraform init -migrate-state` para regresar.
- **Error de permisos sobre el bucket:** el bucket se cifra con KMS; revisa que exista el permiso `storage_agent` sobre la llave (`terraform -chdir=stages/0-bootstrap state list`).
- **Se borró un estado del bucket:** el bucket tiene versionado. Lista versiones con `gcloud storage ls -a gs://BUCKET/3-networks/dev/` y restaura la anterior.
