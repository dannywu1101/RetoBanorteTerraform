# Los cuatro grupos de CLAUDE.md §3.2. Los permisos (iam.tf) se dan siempre a
# estos grupos, nunca a personas; aquí solo se decide quién pertenece a cada uno.
#
# Con manage_groups = false no se crea nada: los grupos los administra Banorte
# y los permisos siguen apuntando a <grupo>@<groups_domain>.
locals {
  groups = {
    gcp-org-admins       = "Arranque inicial de la organización (una sola vez)"
    gcp-red-admins       = "Aprueban cambios de red"
    gcp-seguridad-admins = "Llaves, secretos y políticas"
    gcp-desarrolladores  = "Editan dev; solo lectura en qa y prod"
  }

  group_emails = { for g in keys(local.groups) : g => "${g}@${var.groups_domain}" }

  managed_groups = var.manage_groups ? local.groups : {}

  # Una membresía por par grupo/correo; la clave es "<grupo>/<correo>".
  memberships = var.manage_groups ? merge([
    for g, members in var.group_members : {
      for m in members : "${g}/${m}" => { group = g, member = m }
    }
  ]...) : {}
}

# De aquí sale el ID de cliente de Cloud Identity, que es el padre de los grupos.
data "google_organization" "this" {
  count = var.manage_groups ? 1 : 0

  organization = "organizations/${var.org_id}"
}

resource "google_cloud_identity_group" "this" {
  for_each = local.managed_groups

  display_name = each.key
  description  = each.value
  parent       = "customers/${data.google_organization.this[0].directory_customer_id}"

  group_key {
    id = local.group_emails[each.key]
  }

  # Etiqueta fija que pide la API para un grupo de Google normal; no es una
  # etiqueta de Banorte (los grupos no las admiten).
  labels = {
    "cloudidentity.googleapis.com/groups.discussion_forum" = ""
  }
}

resource "google_cloud_identity_group_membership" "this" {
  for_each = local.memberships

  group = google_cloud_identity_group.this[each.value.group].id

  preferred_member_key {
    id = each.value.member
  }

  roles {
    name = "MEMBER"
  }
}
