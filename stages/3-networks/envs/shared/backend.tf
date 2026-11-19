# Estado remoto en el bucket que crea 0-bootstrap (un prefijo por etapa y
# entorno). El nombre del bucket no va aquí: se pasa al inicializar, así este
# archivo sirve en cualquier proyecto.
#
#   terraform init -backend-config="bucket=$(terraform -chdir=../../../0-bootstrap output -raw state_bucket)"
#
# Para mover un estado local existente al bucket usa -migrate-state, NUNCA
# -reconfigure (ver docs/runbooks/migrar-estado.md).
terraform {
  backend "gcs" {
    prefix = "3-networks/shared"
  }
}
