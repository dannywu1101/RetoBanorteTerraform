# GitOps con Config Sync (ADR 0014): el clúster jala sus manifiestos de un
# paquete en Artifact Registry. Nadie entra al clúster desde fuera para
# desplegar.
#
#   membresía            registra el clúster en la fleet del proyecto
#   función              activa Config Sync (una sola por proyecto)
#   configuración        qué paquete jala, fijado por digest
#   cuenta + permisos    identidad de solo lectura, sin llaves
#
# Config Sync se instala por la API de Google, así que Terraform tampoco
# necesita llegar al plano de control.

locals {
  cluster_name = element(split("/", var.cluster_id), length(split("/", var.cluster_id)) - 1)

  # Cuenta de Kubernetes con la que Config Sync baja el paquete raíz.
  reconciler_ksa = "config-management-system/root-reconciler"
}

resource "google_gke_hub_membership" "this" {
  project       = var.project_id
  membership_id = local.cluster_name
  labels        = var.labels

  endpoint {
    gke_cluster {
      resource_link = "//container.googleapis.com/${var.cluster_id}"
    }
  }
}

# La función es una sola por proyecto (fleet). En sandbox todos los entornos
# comparten proyecto: solo una raíz debe crearla.
resource "google_gke_hub_feature" "configmanagement" {
  count = var.create_feature ? 1 : 0

  project  = var.project_id
  name     = "configmanagement"
  location = "global"
  labels   = var.labels
}

# Identidad con la que el clúster lee el paquete. Sin llaves: solo el
# reconciliador de Config Sync puede usarla, por Workload Identity.
resource "google_service_account" "reconciler" {
  project      = var.project_id
  account_id   = "bnt-${var.env}-config-sync"
  display_name = "Config Sync de ${local.cluster_name}"
  description  = "Lee el paquete de manifiestos de ${var.env}. Solo lectura."
}

resource "google_service_account_iam_member" "workload_identity" {
  service_account_id = google_service_account.reconciler.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.workload_identity_pool}[${local.reconciler_ksa}]"
}

resource "google_artifact_registry_repository_iam_member" "reader" {
  project    = var.project_id
  location   = var.repository_location
  repository = var.repository_name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.reconciler.email}"
}

resource "google_gke_hub_feature_membership" "this" {
  project    = var.project_id
  location   = "global"
  feature    = "configmanagement"
  membership = google_gke_hub_membership.this.membership_id

  configmanagement {
    config_sync {
      enabled       = true
      source_format = "unstructured"
      # Si alguien cambia a mano algo que vino del paquete, se revierte.
      prevent_drift = true

      oci {
        # Por digest, nunca por etiqueta: prod corre exactamente lo que se
        # aprobó en el pull request.
        sync_repo                 = "${var.package}@${var.package_digest}"
        secret_type               = "gcpserviceaccount"
        gcp_service_account_email = google_service_account.reconciler.email
      }
    }
  }

  depends_on = [
    google_gke_hub_feature.configmanagement,
    google_service_account_iam_member.workload_identity,
    google_artifact_registry_repository_iam_member.reader,
  ]
}
