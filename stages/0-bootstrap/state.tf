# Estado remoto de Terraform: un bucket por proyecto semilla, un prefijo por
# etapa y entorno (p. ej. 3-networks/dev). El backend gcs bloquea el estado
# mientras alguien aplica, así que no hace falta construir nada para el lock.

# --- Llave propia (regla 4: datos cifrados con CMEK) ---

resource "google_kms_key_ring" "state" {
  project  = var.project_id
  name     = "bnt-common-tfstate-kr"
  location = var.region # debe coincidir con la ubicación del bucket

  depends_on = [google_project_service.this]
}

resource "google_kms_crypto_key" "state" {
  name            = "bnt-common-tfstate-key"
  key_ring        = google_kms_key_ring.state.id
  rotation_period = var.key_rotation_period
  purpose         = "ENCRYPT_DECRYPT"
  labels          = local.labels

  # Las llaves KMS no se pueden borrar en GCP; destruir solo desactiva sus
  # versiones y dejaría el estado ilegible. Se protege contra borrado.
  lifecycle {
    prevent_destroy = true
  }
}

# Cloud Storage cifra con la llave usando su propia cuenta de servicio
# (service agent). Sin este permiso, crear el bucket falla.
data "google_storage_project_service_account" "this" {
  project = var.project_id

  depends_on = [google_project_service.this]
}

resource "google_kms_crypto_key_iam_member" "storage_agent" {
  crypto_key_id = google_kms_crypto_key.state.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${data.google_storage_project_service_account.this.email_address}"
}

resource "google_kms_crypto_key_iam_member" "admins" {
  for_each = toset(var.kms_admin_groups)

  crypto_key_id = google_kms_crypto_key.state.id
  role          = "roles/cloudkms.admin"
  member        = "group:${each.value}"
}

# --- Bucket de estado ---

resource "google_storage_bucket" "state" {
  # El acceso al bucket queda registrado con los logs de auditoría de acceso a
  # datos de Cloud Storage (audit.tf), que es lo que pide CIS 2.1. Un bucket de
  # access logs aparte duplicaría esa información y necesitaría su propio CMEK.
  #checkov:skip=CKV_GCP_62:El acceso se audita con Data Access audit logs de Cloud Storage (audit.tf)
  project  = var.project_id
  name     = local.state_bucket_name
  location = upper(var.region)
  labels   = local.labels

  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Cada apply guarda una versión nueva; si un estado se daña se puede volver
  # a la anterior.
  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = var.state_noncurrent_versions
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  encryption {
    default_kms_key_name = google_kms_crypto_key.state.id
  }

  # Borrar el bucket borraría el estado de todas las etapas.
  lifecycle {
    prevent_destroy = true
  }

  depends_on = [google_kms_crypto_key_iam_member.storage_agent]
}

resource "google_storage_bucket_iam_member" "admins" {
  for_each = toset(var.state_admin_groups)

  bucket = google_storage_bucket.state.name
  role   = "roles/storage.admin"
  member = "group:${each.value}"
}
