# Permisos aditivos (*_iam_member), nunca autoritativos: no borran los permisos
# que Google u otros agregan por su cuenta. Se crea un solo tipo de recurso,
# según var.scope.

locals {
  # Un elemento por par alias/rol; la clave es "<alias>/<rol>".
  members = merge([
    for alias, b in var.bindings : {
      for role in b.roles : "${alias}/${role}" => { member = b.member, role = role }
    }
  ]...)
}

resource "google_folder_iam_member" "this" {
  for_each = var.scope == "folder" ? local.members : {}

  folder = var.target_id
  role   = each.value.role
  member = each.value.member
}

resource "google_organization_iam_member" "this" {
  for_each = var.scope == "organization" ? local.members : {}

  org_id = trimprefix(var.target_id, "organizations/")
  role   = each.value.role
  member = each.value.member
}

resource "google_project_iam_member" "this" {
  for_each = var.scope == "project" ? local.members : {}

  project = var.target_id
  role    = each.value.role
  member  = each.value.member
}
