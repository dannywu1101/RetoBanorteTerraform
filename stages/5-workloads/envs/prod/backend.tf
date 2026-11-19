# Estado remoto en el bucket de 0-bootstrap. El bucket se pasa al inicializar:
#
#   terraform init -backend-config="bucket=<salida state_bucket de 0-bootstrap>"
terraform {
  backend "gcs" {
    prefix = "5-workloads/prod"
  }
}
