# Un keyring de Cloud KMS con sus llaves (regla 4: datos cifrados con llaves
# propias, CMEK). Cada llave se da solo a los service agents que la usan.
#
# OJO: en GCP los keyrings y las llaves NO se pueden borrar. Destruir solo
# desactiva las versiones de una llave y dejaría ilegibles los datos que cifró.

locals {
  # Un permiso por cada par (llave, alias). La clave del for_each usa el alias,
  # no el email, porque el email de un service agent recién creado no se
  # conoce hasta el apply.
  key_members = merge([
    for key, members in var.keys : {
      for alias, m in members : "${key}/${alias}" => { key = key, member = m }
    }
  ]...)
}

resource "google_kms_key_ring" "this" {
  project  = var.project_id
  name     = var.keyring_name
  location = var.location
}

resource "google_kms_crypto_key" "this" {
  for_each = var.keys

  name            = each.key
  key_ring        = google_kms_key_ring.this.id
  purpose         = "ENCRYPT_DECRYPT"
  rotation_period = var.rotation_period
  labels          = var.labels

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_kms_crypto_key_iam_member" "encrypter_decrypter" {
  for_each = local.key_members

  crypto_key_id = google_kms_crypto_key.this[each.value.key].id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = each.value.member
}
