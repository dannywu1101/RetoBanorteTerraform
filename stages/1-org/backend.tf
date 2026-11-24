# Estado remoto en el bucket de 0-bootstrap. El bucket se pasa al inicializar:
#
#   terraform init -backend-config="bucket=$(terraform -chdir=../0-bootstrap output -raw state_bucket)"
#
# Esta raíz NO está en TF_ROOTS ni en ningún workflow: no hay organización
# donde aplicarla (ver README.md).
terraform {
  backend "gcs" {
    prefix = "1-org"
  }
}
