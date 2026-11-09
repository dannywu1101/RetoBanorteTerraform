# Backend local TEMPORAL: la etapa 0-bootstrap aún no existe, así que no hay
# bucket de estado. Cuando exista, borra este archivo, copia backend.tf.example
# como backend.tf y corre: terraform init -migrate-state
terraform {
  backend "local" {}
}
