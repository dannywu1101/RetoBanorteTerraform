# Carpetas de la organización. Una por cada entrada de var.folders; la clave
# identifica la carpeta en el estado, así que quitar una no recrea las demás.
# Las carpetas de GCP no admiten etiquetas.
resource "google_folder" "this" {
  for_each = var.folders

  display_name        = each.value
  parent              = var.parent
  deletion_protection = var.deletion_protection
}
