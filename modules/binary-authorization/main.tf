# Binary Authorization: GKE solo corre imágenes firmadas (paso 4 del Diagrama 3
# de CLAUDE.md §3.5).
#
#   llave de firma (KMS)  →  quien construye la imagen la firma
#   nota + attestor       →  guardan y verifican esas firmas
#   política              →  qué hace cada clúster con una imagen sin firma
#
# La política es UNA por proyecto. Los clústeres la aplican al activar
# binary_authorization en el módulo gke.

locals {
  attestor_id = "projects/${var.project_id}/attestors/${var.attestor_name}"

  # Versiones de la llave que el attestor acepta. La 1 la crea KMS junto con la
  # llave; las demás se crean aquí (rotación manual, ADR 0011).
  key_versions       = toset([for v in var.signing_key_versions : tostring(v)])
  extra_key_versions = setsubtract(local.key_versions, ["1"])

  enforcement_modes = {
    ENFORCE = "ENFORCED_BLOCK_AND_AUDIT_LOG" # bloquea y registra
    DRYRUN  = "DRYRUN_AUDIT_LOG_ONLY"        # deja pasar y registra
  }
}

# Llave asimétrica con la que se firman las imágenes. La privada nunca sale de
# KMS; el attestor verifica con la pública.
resource "google_kms_crypto_key" "signer" {
  #checkov:skip=CKV_GCP_43:Cloud KMS no rota automáticamente las llaves asimétricas; la rotación es manual (ADR 0011)
  name     = var.signing_key_name
  key_ring = var.keyring_id
  purpose  = "ASYMMETRIC_SIGN"
  labels   = var.labels

  version_template {
    algorithm        = "EC_SIGN_P256_SHA256"
    protection_level = "SOFTWARE"
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Versiones nuevas de la llave. Quitar una de signing_key_versions la destruye
# en KMS (queda programada para borrarse); por eso antes hay que volver a
# firmar las imágenes con la versión nueva (docs/runbooks/rotar-llave-firma.md).
resource "google_kms_crypto_key_version" "extra" {
  for_each = local.extra_key_versions

  crypto_key = google_kms_crypto_key.signer.id

  lifecycle {
    # KMS numera las versiones en orden; si alguien creó una a mano, el número
    # no coincidiría y el attestor confiaría en la versión equivocada.
    postcondition {
      condition     = endswith(self.name, "/cryptoKeyVersions/${each.key}")
      error_message = "KMS asignó un número de versión distinto al pedido en signing_key_versions. Revisa las versiones existentes de la llave antes de continuar."
    }
  }
}

data "google_kms_crypto_key_version" "signer" {
  for_each = local.key_versions

  crypto_key = google_kms_crypto_key.signer.id
  version    = tonumber(each.key)

  depends_on = [google_kms_crypto_key_version.extra]
}

# Nota de Container Analysis: cada firma es una "ocurrencia" de esta nota.
resource "google_container_analysis_note" "this" {
  project = var.project_id
  name    = "${var.attestor_name}-note"

  attestation_authority {
    hint {
      human_readable_name = "Imágenes construidas y firmadas por el pipeline de Banorte"
    }
  }
}

resource "google_binary_authorization_attestor" "this" {
  project     = var.project_id
  name        = var.attestor_name
  description = "Verifica que la imagen fue firmada con la llave ${var.signing_key_name}"

  attestation_authority_note {
    note_reference = google_container_analysis_note.this.name

    # Una llave pública por versión aceptada. Durante una rotación hay dos.
    dynamic "public_keys" {
      for_each = data.google_kms_crypto_key_version.signer

      content {
        id = public_keys.value.id

        pkix_public_key {
          public_key_pem = public_keys.value.public_key[0].pem
          # Nombre que usa Binary Authorization para EC_SIGN_P256_SHA256 de KMS.
          signature_algorithm = "ECDSA_P256_SHA256"
        }
      }
    }
  }
}

resource "google_binary_authorization_policy" "this" {
  project = var.project_id

  # Las imágenes de sistema de Google (las que GKE necesita para funcionar)
  # quedan exentas; sin esto el clúster no podría arrancar sus propios pods.
  global_policy_evaluation_mode = "ENABLE"

  # Todo clúster sin regla propia: sin firma no corre.
  default_admission_rule {
    evaluation_mode         = "REQUIRE_ATTESTATION"
    enforcement_mode        = local.enforcement_modes["ENFORCE"]
    require_attestations_by = [local.attestor_id]
  }

  dynamic "cluster_admission_rules" {
    for_each = var.cluster_rules

    content {
      cluster                 = cluster_admission_rules.key
      evaluation_mode         = "REQUIRE_ATTESTATION"
      enforcement_mode        = local.enforcement_modes[cluster_admission_rules.value]
      require_attestations_by = [local.attestor_id]
    }
  }

  depends_on = [google_binary_authorization_attestor.this]
}

# Quien firma necesita cuatro permisos: usar la llave, adjuntar la firma a la
# nota, listar las firmas de la nota (para comprobar la suya) y leer el attestor.
resource "google_kms_crypto_key_iam_member" "signer" {
  for_each = var.signers

  crypto_key_id = google_kms_crypto_key.signer.id
  role          = "roles/cloudkms.signerVerifier"
  member        = each.value
}

resource "google_container_analysis_note_iam_member" "attacher" {
  for_each = var.signers

  project = var.project_id
  note    = google_container_analysis_note.this.name
  role    = "roles/containeranalysis.notes.attacher"
  member  = each.value
}

resource "google_container_analysis_note_iam_member" "occurrences_viewer" {
  for_each = var.signers

  project = var.project_id
  note    = google_container_analysis_note.this.name
  role    = "roles/containeranalysis.notes.occurrences.viewer"
  member  = each.value
}

resource "google_binary_authorization_attestor_iam_member" "viewer" {
  for_each = var.signers

  project  = var.project_id
  attestor = google_binary_authorization_attestor.this.name
  role     = "roles/binaryauthorization.attestorsViewer"
  member   = each.value
}
