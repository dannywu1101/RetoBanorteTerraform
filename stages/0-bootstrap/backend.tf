# Estado de 0-bootstrap en el bucket que esta misma etapa creó. El primer
# apply corrió con estado local y después se migró aquí
# (docs/runbooks/migrar-estado.md). El nombre del bucket no es secreto.
terraform {
  backend "gcs" {
    bucket = "bnt-common-tfstate-931294596609"
    prefix = "0-bootstrap"
  }
}
