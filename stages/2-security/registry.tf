# Repositorio común de imágenes (ADR 0012). Vive aquí porque necesita su llave
# CMEK y porque es parte de la misma cadena que Binary Authorization:
# construir -> subir -> firmar -> desplegar solo lo firmado.

locals {
  # Cuenta del pipeline de build. La crea 0-bootstrap (sin llaves, con Workload
  # Identity); aquí solo se le dan permisos sobre el repositorio y la firma.
  build_sa = "serviceAccount:bnt-common-build@${var.project_id}.iam.gserviceaccount.com"

  # Quién puede firmar: el pipeline de build, más lo que se pase por variable.
  image_signers = merge({ build = local.build_sa }, var.image_signers)
}

module "images" {
  source = "../../modules/artifact-registry"

  project_id = var.project_id
  kms_key    = module.kms["common-usc1"].key_ids["ar"]
  writers    = { build = local.build_sa }
  labels     = merge(local.base_labels, { env = "common" })

  # El agente de Artifact Registry debe poder usar la llave antes de crear el
  # repositorio.
  depends_on = [module.kms]
}

# Repositorio de paquetes de manifiestos (ADR 0014). El workflow Build publica
# aquí lo que cada clúster con GitOps debe correr; Config Sync lo jala por
# digest. Va separado de las imágenes para dar permisos distintos: los
# clústeres leen este repositorio con su propia cuenta de solo lectura.
module "config_packages" {
  source = "../../modules/artifact-registry"

  project_id    = var.project_id
  repository_id = "bnt-common-config"
  kms_key       = module.kms["common-usc1"].key_ids["ar"]
  writers       = { build = local.build_sa }
  labels        = merge(local.base_labels, { env = "common" })

  depends_on = [module.kms]
}
