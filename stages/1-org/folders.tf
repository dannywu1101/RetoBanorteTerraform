# Carpetas de la organización (CLAUDE.md §3.1). Las carpetas de GCP no admiten
# etiquetas.
#
# DESVIACIÓN (pendiente de decisión del dueño): el diseño las llama bootstrap,
# common, dev, qa y prod, pero modules/folder exige un nombre visible de al
# menos 3 caracteres y "qa" no pasa. Para que las cinco sean uniformes, el
# nombre visible es bnt-<clave>. La clave (la que usan las demás etapas) sí es
# la del diseño.
locals {
  folder_keys = ["bootstrap", "common", "dev", "qa", "prod"]
  folders     = { for k in local.folder_keys : k => "bnt-${k}" }
}

module "folders" {
  source = "../../modules/folder"

  parent  = "organizations/${var.org_id}"
  folders = local.folders
}
