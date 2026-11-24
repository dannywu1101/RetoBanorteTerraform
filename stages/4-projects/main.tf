# 4-projects: proyectos de servicio de cada entorno y perímetro de prod.
#   - Un proyecto por entrada de var.projects (bnt-dev-app-01, bnt-qa-app-01,
#     bnt-prod-app-01), en la carpeta de su entorno, con sus APIs.
#   - Adjunto opcional a la Shared VPC de 3-networks/<entorno>.
#   - Perímetro de VPC Service Controls solo con los proyectos de prod, en
#     dry-run por defecto.
#
# SIN DESPLEGAR: necesita una organización de GCP y la etapa 1-org aplicada.
# Se prueba solo con terraform test y proveedor simulado (ver README.md).
#
# Lee las carpetas y la organización de 1-org, las cuentas del pipeline de
# 0-bootstrap y el proyecto host de 3-networks/<entorno>, todo desde el bucket.

locals {
  org       = data.terraform_remote_state.org.outputs
  bootstrap = data.terraform_remote_state.bootstrap.outputs

  # 1-org publica org_id; se acepta con o sin el prefijo organizations/.
  organization_id = trimprefix(local.org.org_id, "organizations/")

  # Las variables de esta etapa no incluyen app ni owner: son fijas.
  base_labels = {
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = var.cost_center
    managed_by  = "terraform"
  }

  # Lo que recibe el módulo project por cada proyecto.
  project_settings = {
    for k, p in var.projects : k => {
      folder_key              = p.folder_key
      function                = p.function
      sequence                = p.sequence
      folder_id               = local.org.folder_ids[p.folder_key]
      shared_vpc_host_project = p.attach_shared_vpc ? data.terraform_remote_state.network[k].outputs.project_id : null
      labels                  = merge(local.base_labels, { env = p.folder_key })
    }
  }

  # Solo los proyectos de prod entran al perímetro.
  perimeter_project_numbers = {
    for k, p in var.projects : k => module.projects[k].project_number if p.folder_key == "prod"
  }

  # Las cuentas del pipeline deben poder entrar al perímetro; si no, el plan y
  # el apply de prod quedarían bloqueados al pasar a modo forzado.
  perimeter_ingress_identities = {
    tf_plan  = "serviceAccount:${local.bootstrap.plan_service_account}"
    tf_apply = "serviceAccount:${local.bootstrap.apply_service_account}"
  }
}

data "terraform_remote_state" "org" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "1-org"
  }
}

data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "0-bootstrap"
  }
}

# Solo se lee la red de los proyectos que se adjuntan a una Shared VPC.
data "terraform_remote_state" "network" {
  for_each = { for k, p in var.projects : k => p if p.attach_shared_vpc }

  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "3-networks/${each.value.folder_key}"
  }
}

module "projects" {
  source   = "../../modules/project"
  for_each = local.project_settings

  folder_key              = each.value.folder_key
  function                = each.value.function
  sequence                = each.value.sequence
  folder_id               = each.value.folder_id
  billing_account         = var.billing_account
  apis                    = var.apis
  shared_vpc_host_project = each.value.shared_vpc_host_project
  labels                  = each.value.labels
}

# Perímetro de prod. Vive aquí y no en 2-security porque necesita el número
# del proyecto de prod, que sale de esta etapa (propuesta, punto 8.3).
module "vpc_sc" {
  source = "../../modules/vpc-sc"
  count  = var.vpc_sc_enabled ? 1 : 0

  organization_id    = local.organization_id
  access_policy_id   = var.access_policy_id
  project_numbers    = local.perimeter_project_numbers
  ingress_identities = local.perimeter_ingress_identities
  dry_run            = var.vpc_sc_dry_run
}
