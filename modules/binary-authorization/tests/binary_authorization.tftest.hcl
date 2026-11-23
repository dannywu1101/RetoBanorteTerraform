# Pruebas del módulo binary-authorization. Proveedor simulado: no tocan GCP.

mock_provider "google" {}

# La llave pública solo existe después de crear la llave; aquí se simula.
override_data {
  target = data.google_kms_crypto_key_version.signer
  values = {
    id         = "//cloudkms.googleapis.com/v1/projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/image-signing/cryptoKeyVersions/1"
    public_key = [{ pem = "-----BEGIN PUBLIC KEY-----\nprueba\n-----END PUBLIC KEY-----\n", algorithm = "EC_SIGN_P256_SHA256" }]
  }
}

variables {
  project_id = "bnt-sandbox-test"
  keyring_id = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-common-sec-usc1-kr"
  cluster_rules = {
    "us-central1.bnt-dev-app-gke" = "DRYRUN"
  }
  labels = {
    env         = "common"
    app         = "security"
    owner       = "gcp-seguridad-admins"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "llave_de_firma_asimetrica" {
  command = plan

  assert {
    condition     = google_kms_crypto_key.signer.purpose == "ASYMMETRIC_SIGN" && google_kms_crypto_key.signer.version_template[0].algorithm == "EC_SIGN_P256_SHA256"
    error_message = "La llave de firma debe ser asimétrica (EC P-256)."
  }

  assert {
    condition     = google_kms_crypto_key.signer.key_ring == var.keyring_id && google_kms_crypto_key.signer.name == "image-signing"
    error_message = "La llave debe vivir en el keyring indicado."
  }

  assert {
    condition     = google_kms_crypto_key.signer.labels["managed_by"] == "terraform"
    error_message = "La llave debe llevar las etiquetas obligatorias."
  }
}

run "attestor_con_la_llave_publica" {
  command = plan

  assert {
    condition     = google_binary_authorization_attestor.this.name == "bnt-common-build-attestor"
    error_message = "El attestor debe usar el nombre por defecto de la convención."
  }

  assert {
    condition     = google_binary_authorization_attestor.this.attestation_authority_note[0].public_keys[0].pkix_public_key[0].signature_algorithm == "ECDSA_P256_SHA256"
    error_message = "El attestor debe verificar con el algoritmo de la llave de firma."
  }

  assert {
    condition     = google_container_analysis_note.this.name == "bnt-common-build-attestor-note"
    error_message = "La nota debe llamarse como el attestor."
  }
}

run "politica_bloquea_por_defecto" {
  command = plan

  assert {
    condition     = google_binary_authorization_policy.this.default_admission_rule[0].evaluation_mode == "REQUIRE_ATTESTATION" && google_binary_authorization_policy.this.default_admission_rule[0].enforcement_mode == "ENFORCED_BLOCK_AND_AUDIT_LOG"
    error_message = "Por defecto las imágenes sin firma deben bloquearse."
  }

  assert {
    condition     = google_binary_authorization_policy.this.default_admission_rule[0].require_attestations_by == toset(["projects/bnt-sandbox-test/attestors/bnt-common-build-attestor"])
    error_message = "La regla por defecto debe exigir la firma del attestor."
  }

  assert {
    condition     = google_binary_authorization_policy.this.global_policy_evaluation_mode == "ENABLE"
    error_message = "Las imágenes de sistema de Google deben seguir permitidas."
  }
}

run "regla_por_cluster_en_auditoria" {
  command = plan

  assert {
    condition     = length(google_binary_authorization_policy.this.cluster_admission_rules) == 1
    error_message = "Debe haber una regla por cada entrada de cluster_rules."
  }

  assert {
    condition = alltrue([
      for r in google_binary_authorization_policy.this.cluster_admission_rules :
      r.cluster == "us-central1.bnt-dev-app-gke" && r.enforcement_mode == "DRYRUN_AUDIT_LOG_ONLY" && r.evaluation_mode == "REQUIRE_ATTESTATION"
    ])
    error_message = "El clúster en DRYRUN debe evaluar la firma pero solo registrar en auditoría."
  }
}

run "sin_firmantes_por_defecto" {
  command = plan

  assert {
    condition     = length(google_kms_crypto_key_iam_member.signer) == 0 && length(google_container_analysis_note_iam_member.attacher) == 0 && length(google_container_analysis_note_iam_member.occurrences_viewer) == 0 && length(google_binary_authorization_attestor_iam_member.viewer) == 0
    error_message = "Sin signers no debe otorgarse ningún permiso de firma."
  }
}

run "permisos_de_firma" {
  command = plan

  variables {
    signers = { build = "serviceAccount:bnt-common-build@bnt-sandbox-test.iam.gserviceaccount.com" }
  }

  assert {
    condition     = google_kms_crypto_key_iam_member.signer["build"].role == "roles/cloudkms.signerVerifier"
    error_message = "El firmante solo debe poder firmar y verificar, no administrar la llave."
  }

  assert {
    condition     = google_container_analysis_note_iam_member.attacher["build"].role == "roles/containeranalysis.notes.attacher"
    error_message = "El firmante debe poder adjuntar firmas a la nota."
  }

  assert {
    condition     = google_container_analysis_note_iam_member.occurrences_viewer["build"].role == "roles/containeranalysis.notes.occurrences.viewer"
    error_message = "El firmante debe poder listar las firmas de la nota para comprobar la suya."
  }

  assert {
    condition     = google_binary_authorization_attestor_iam_member.viewer["build"].role == "roles/binaryauthorization.attestorsViewer"
    error_message = "El firmante debe poder leer el attestor."
  }
}

run "falla_con_firmante_persona" {
  command = plan

  variables {
    signers = { persona = "user:alguien@example.com" }
  }

  expect_failures = [var.signers]
}

run "falla_con_modo_desconocido" {
  command = plan

  variables {
    cluster_rules = { "us-central1.bnt-dev-app-gke" = "ALLOW" }
  }

  expect_failures = [var.cluster_rules]
}

run "falla_con_cluster_en_region_no_permitida" {
  command = plan

  variables {
    cluster_rules = { "europe-west1.bnt-dev-app-gke" = "DRYRUN" }
  }

  expect_failures = [var.cluster_rules]
}

run "falla_con_keyring_invalido" {
  command = plan

  variables {
    keyring_id = "bnt-common-sec-usc1-kr"
  }

  expect_failures = [var.keyring_id]
}

# --- Rotación de la llave de firma (docs/runbooks/rotar-llave-firma.md) ---

run "por_defecto_solo_la_version_1" {
  command = plan

  assert {
    condition     = length(google_kms_crypto_key_version.extra) == 0
    error_message = "La versión 1 la crea KMS con la llave; no debe crearse ninguna versión extra por defecto."
  }

  assert {
    condition     = length(google_binary_authorization_attestor.this.attestation_authority_note[0].public_keys) == 1
    error_message = "Por defecto el attestor acepta una sola versión de la llave."
  }
}

run "rotacion_acepta_la_version_vieja_y_la_nueva" {
  command = plan

  variables {
    signing_key_versions = [1, 2]
  }

  override_resource {
    target          = google_kms_crypto_key_version.extra
    override_during = plan
    values = {
      name = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/image-signing/cryptoKeyVersions/2"
    }
  }

  assert {
    condition     = toset(keys(google_kms_crypto_key_version.extra)) == toset(["2"])
    error_message = "Solo debe crearse la versión 2; la 1 ya existe."
  }

  assert {
    condition     = length(google_binary_authorization_attestor.this.attestation_authority_note[0].public_keys) == 2
    error_message = "Durante la rotación el attestor debe aceptar las dos versiones."
  }
}

run "falla_si_kms_asigna_otro_numero_de_version" {
  command = plan

  variables {
    signing_key_versions = [1, 2]
  }

  override_resource {
    target          = google_kms_crypto_key_version.extra
    override_during = plan
    values = {
      name = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-common-sec-usc1-kr/cryptoKeys/image-signing/cryptoKeyVersions/5"
    }
  }

  expect_failures = [google_kms_crypto_key_version.extra]
}

run "falla_sin_versiones" {
  command = plan

  variables {
    signing_key_versions = []
  }

  expect_failures = [var.signing_key_versions]
}

run "falla_con_version_repetida_o_invalida" {
  command = plan

  variables {
    signing_key_versions = [0, 2, 2]
  }

  expect_failures = [var.signing_key_versions]
}
