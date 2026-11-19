# Estado remoto en el bucket de 0-bootstrap. El bucket se pasa al inicializar:
#
#   terraform init -backend-config="bucket=$(terraform -chdir=../0-bootstrap output -raw state_bucket)"
terraform {
  backend "gcs" {
    prefix = "2-security"
  }
}
