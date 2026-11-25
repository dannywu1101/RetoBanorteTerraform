# Cloud Run de dev: la imagen demo firmada, como servicio interno.
#
#   - Ingreso solo interno: se llama desde la red de dev (pods incluidos), no
#     desde internet.
#   - Solo lo puede invocar la cuenta de la aplicación de dev.
#   - Binary Authorization siempre activa: una imagen sin firma no arranca.
#   - Imagen cifrada con la llave run de dev (2-security).
#
# Apagado por defecto: sin digest no se crea. Se enciende con un PR que ponga
# en run_image_digest el digest que da el workflow Build, y se apaga volviendo
# a null. Escala a cero: sin tráfico no cobra instancias.

module "run" {
  source = "../../../../modules/cloud-run"
  count  = var.run_image_digest == null ? 0 : 1

  apply_service_account = local.apply_sa

  project_id = local.project_id
  env        = local.env
  name       = "demo"
  region     = local.region
  image      = "${local.security.image_repository_url}/demo@${var.run_image_digest}"
  kms_key    = local.keys["run"]
  network_id = local.network.network_id
  subnet_id  = local.network.subnets["usc1"].id

  # El correo se arma con el account_id (no se lee el email del recurso) para
  # que se conozca al planear: el módulo lo usa como llave de un for_each.
  invoker_members = ["serviceAccount:${google_service_account.app.account_id}@${local.project_id}.iam.gserviceaccount.com"]

  deletion_protection = var.deletion_protection
  labels              = local.labels
}
