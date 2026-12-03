# 3-networks / prod: spoke del entorno de producción.
# A diferencia de dev y qa, prod tiene una segunda región (us-east4) para DR:
# su subred (con rangos de pods y services para el clúster de DR), su subred
# proxy-only y su propio Cloud NAT (el módulo crea un NAT por cada región que
# tenga subredes, y cubre también los rangos secundarios). El perímetro de VPC Service Controls que
# envuelve a prod se define en 2-security, no aquí.
# Requiere que envs/shared ya esté aplicado: de su estado salen la VPC del hub,
# el modo de despliegue y los bloques contra los que se valida el solapamiento.

locals {
  env = "prod"

  shared = data.terraform_remote_state.shared.outputs

  # En sandbox el spoke vive en el mismo proyecto que el hub.
  project_id = coalesce(var.project_id, local.shared.hub_project_id)

  # Los /16 de dev y qa: se validan contra solapamiento y se niegan en el firewall.
  other_env_cidrs = [for env, cidr in local.shared.environment_cidrs : cidr if env != local.env]

  labels = {
    env         = local.env
    app         = var.app
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "terraform"
  }
}

# Estado de envs/shared: local mientras no exista el bucket de 0-bootstrap.
data "terraform_remote_state" "shared" {
  backend = var.state_bucket == null ? "local" : "gcs"

  config = var.state_bucket == null ? {
    path = "${path.module}/../shared/terraform.tfstate"
    } : {
    bucket = var.state_bucket
    prefix = "3-networks/shared"
  }
}

module "spoke" {
  source = "../../../../modules/network-spoke"

  project_id = local.project_id
  env        = local.env

  subnets                    = var.subnets
  proxy_only_subnets         = var.proxy_only_subnets
  psa_cidr                   = var.psa_cidr
  additional_psa_range_names = google_compute_global_address.ids[*].name

  hub_network_self_link = local.shared.hub_network_self_link
  hub_network_name      = local.shared.hub_network_name

  # Contra estos bloques se verifica que prod no se solape.
  hub_cidr        = local.shared.hub_cidr
  onprem_cidrs    = local.shared.onprem_cidrs
  other_env_cidrs = local.other_env_cidrs

  # Shared VPC solo cuando cada VPC tiene su propio proyecto.
  enable_shared_vpc_host = local.shared.mode == "landing_zone"

  labels = local.labels
}

# Deny-all por defecto; prod solo habla consigo mismo, con IAP, con los health
# checks y con la oficina en los puertos definidos. dev y qa quedan negados.
# La misma política cubre la subred de DR en us-east4: es global a la VPC.
module "firewall" {
  source = "../../../../modules/firewall"

  project_id = local.project_id
  env        = local.env
  network_id = module.spoke.network_id

  internal_cidrs       = [local.shared.environment_cidrs[local.env]]
  other_env_cidrs      = local.other_env_cidrs
  onprem_cidrs         = local.shared.onprem_cidrs
  onprem_allowed_ports = var.onprem_allowed_ports

  use_hierarchical_policy = var.use_hierarchical_firewall
  folder_id               = var.folder_id
}

module "dns" {
  source = "../../../../modules/dns"

  project_id     = local.project_id
  env            = local.env
  network_id     = module.spoke.network_id
  hub_network_id = local.shared.hub_network_id

  googleapis_vip = local.shared.googleapis_vip
  # try(): si shared no define dominio on-prem, la salida es null y Terraform
  # no la guarda en el estado, así que el atributo ni siquiera existe.
  onprem_dns_domain = try(local.shared.onprem_dns_domain, null)

  labels = local.labels
}
