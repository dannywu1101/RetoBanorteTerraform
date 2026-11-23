# Balanceador interno de aplicación de dev (paso 3 del recorrido de una
# solicitud), delante del servicio de Cloud Run (run.tf).
#
#   cliente en la red de dev -> IP privada del balanceador -> NEG serverless
#     -> Cloud Run
#
# El NEG serverless se crea aquí y no en el módulo: internal-lb recibe los
# backends por ID. No pide regla de firewall (el backend no está en la VPC).
#
# DEUDA: solo HTTP (puerto 80). No hay certificado ni dominio (dependen de
# Banorte), así que no hay listener HTTPS. El tráfico no sale de la red de dev,
# pero viaja sin cifrar entre el cliente y el balanceador.
#
# El balanceador no quita la autenticación: quien llame sigue necesitando un
# token de identidad de una cuenta con permiso de invocar el servicio.
# SIN COMPROBAR, lo primero a probar al encenderlo: que el balanceador reenvíe
# ese token. Si no lo hace, Cloud Run responde 403 (el único invocador es la
# cuenta de la aplicación de dev).
#
# Cuesta mientras existe, por eso ilb_enabled es false por defecto. Solo se
# puede encender con Cloud Run encendido (run_image_digest con un digest).

locals {
  ilb_count = var.ilb_enabled && var.run_image_digest != null ? 1 : 0
}

resource "google_compute_region_network_endpoint_group" "run" {
  count = local.ilb_count

  project               = local.project_id
  name                  = "bnt-${local.env}-run-demo-neg"
  region                = local.region
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = module.run[0].name
  }
}

module "ilb" {
  source = "../../../../modules/internal-lb"
  count  = local.ilb_count

  project_id        = local.project_id
  env               = local.env
  region            = local.region
  network           = local.network.network_self_link
  subnetwork        = local.network.subnets["usc1"].self_link
  proxy_only_subnet = local.network.proxy_only_subnets["usc1"]

  backend_type = "serverless_neg"
  backends = {
    run = { group = google_compute_region_network_endpoint_group.run[0].id }
  }

  # Sin certificado: solo HTTP. Ver la deuda de arriba.
  allow_plain_http = true

  labels = local.labels
}
