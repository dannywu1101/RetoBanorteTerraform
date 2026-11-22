# Bucket de datos de una aplicación: cifrado con llave propia (regla 4), sin
# acceso público y con versionado para recuperar objetos borrados o dañados.
resource "google_storage_bucket" "this" {
  # El acceso queda registrado con los logs de auditoría de acceso a datos de
  # Cloud Storage que activa 0-bootstrap para todo el proyecto (CIS 2.1).
  #checkov:skip=CKV_GCP_62:El acceso se audita con Data Access audit logs de Cloud Storage (0-bootstrap/audit.tf)
  project       = var.project_id
  name          = var.name
  location      = upper(var.location)
  storage_class = "STANDARD"
  labels        = var.labels
  force_destroy = var.force_destroy

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = var.noncurrent_versions
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  dynamic "lifecycle_rule" {
    for_each = var.retention_days == null ? [] : [var.retention_days]
    content {
      condition {
        age = lifecycle_rule.value
      }
      action {
        type = "Delete"
      }
    }
  }

  encryption {
    default_kms_key_name = var.kms_key
  }
}
