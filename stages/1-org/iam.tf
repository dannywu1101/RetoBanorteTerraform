# Permisos por grupo (tabla de la sección 6 de la propuesta y CLAUDE.md §3.2).
# Siempre a grupos, nunca a personas: modules/iam rechaza cualquier user:.
#
# Nombres de los roles cotejados el 2 dic 2026 con la referencia oficial
# (https://docs.cloud.google.com/iam/docs/roles-permissions/<servicio>): todos
# existen con esa ortografía. orgpolicy.policyAdmin solo se puede dar en la
# organización, y así se da aquí. mock_provider no los valida: que GCP acepte
# cada permiso solo se ve al aplicar.
locals {
  security_roles = [
    "roles/cloudkms.admin",
    "roles/secretmanager.admin",
    "roles/iam.securityReviewer",
    "roles/logging.privateLogViewer",
  ]

  developer_edit_roles = [
    "roles/container.developer",
    "roles/run.developer",
    "roles/cloudsql.client",
    "roles/storage.objectUser",
    "roles/logging.viewer",
    "roles/monitoring.viewer",
  ]

  developer_read_roles = [
    "roles/browser",
    "roles/container.viewer",
    "roles/compute.viewer",
    "roles/cloudsql.viewer",
    "roles/logging.viewer",
    "roles/monitoring.viewer",
  ]

  # carpeta => grupo => roles
  folder_roles = {
    bootstrap = {
      gcp-org-admins       = ["roles/resourcemanager.folderAdmin", "roles/resourcemanager.projectCreator"]
      gcp-seguridad-admins = local.security_roles
    }
    common = {
      gcp-red-admins       = ["roles/compute.networkAdmin", "roles/compute.securityAdmin", "roles/dns.admin"]
      gcp-seguridad-admins = local.security_roles
    }
    dev = {
      gcp-red-admins       = ["roles/compute.networkViewer"]
      gcp-seguridad-admins = local.security_roles
      gcp-desarrolladores  = local.developer_edit_roles
    }
    qa = {
      gcp-red-admins       = ["roles/compute.networkViewer"]
      gcp-seguridad-admins = local.security_roles
      gcp-desarrolladores  = local.developer_read_roles
    }
    prod = {
      gcp-red-admins       = ["roles/compute.networkViewer"]
      gcp-seguridad-admins = local.security_roles
      gcp-desarrolladores  = local.developer_read_roles
    }
  }

  # Roles que solo existen a nivel de organización. La propuesta los lista pero
  # no dice a qué grupo van; este reparto es una SUPOSICIÓN (ver README,
  # "Desviaciones"): el arranque a gcp-org-admins y las políticas a seguridad.
  org_roles = {
    gcp-org-admins       = ["roles/resourcemanager.organizationAdmin"]
    gcp-seguridad-admins = ["roles/orgpolicy.policyAdmin", "roles/accesscontextmanager.policyAdmin"]
  }

  pipeline_enabled = length(var.pipeline_org_roles) > 0
}

module "iam_folders" {
  source   = "../../modules/iam"
  for_each = local.folder_roles

  scope     = "folder"
  target_id = module.folders.folder_ids[each.key]

  bindings = {
    for group, roles in each.value : group => {
      member = "group:${local.group_emails[group]}"
      roles  = roles
    }
  }

  # Si Terraform crea los grupos, deben existir antes de darles permisos.
  depends_on = [google_cloud_identity_group.this]
}

# La cuenta de apply la crea 0-bootstrap; solo se lee si se le piden roles.
data "terraform_remote_state" "bootstrap" {
  count = local.pipeline_enabled ? 1 : 0

  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "0-bootstrap"
  }
}

module "iam_org" {
  source = "../../modules/iam"

  scope     = "organization"
  target_id = "organizations/${var.org_id}"

  bindings = merge(
    {
      for group, roles in local.org_roles : group => {
        member = "group:${local.group_emails[group]}"
        roles  = roles
      }
    },
    local.pipeline_enabled ? {
      pipeline = {
        member = "serviceAccount:${data.terraform_remote_state.bootstrap[0].outputs.apply_service_account}"
        roles  = var.pipeline_org_roles
      }
    } : {},
  )

  depends_on = [google_cloud_identity_group.this]
}
