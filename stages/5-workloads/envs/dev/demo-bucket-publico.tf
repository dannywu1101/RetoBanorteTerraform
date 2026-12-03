# ============================================================================
# DEMO: NO FUSIONAR. Existe solo para demostrar que el pipeline rechaza un
# bucket público (docs/runbooks/politicas-como-codigo.md). No guarda datos.
# ============================================================================
# Viola la regla bucket_publico dos veces a propósito: no declara
# public_access_prevention = "enforced" y da lectura a allUsers. Trae las 5
# etiquetas para que la única regla que dispare sea la del bucket público.
resource "google_storage_bucket" "demo_publico" {
  project                     = local.project_id
  name                        = "bnt-${local.env}-demo-publico-${data.google_project.this.number}"
  location                    = local.region
  uniform_bucket_level_access = true
  force_destroy               = true
  labels                      = local.labels
}

resource "google_storage_bucket_iam_member" "demo_publico_lectura" {
  bucket = google_storage_bucket.demo_publico.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}
