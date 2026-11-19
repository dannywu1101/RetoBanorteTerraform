# Paso 1: el primer apply corre con estado local, porque el bucket todavía no
# existe. Paso 2: se migra este mismo estado al bucket que acaba de crearse
# (ver docs/runbooks/migrar-estado.md).
terraform {
  backend "local" {}
}
