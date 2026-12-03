# Clúster GKE Autopilot privado (paso 4 del Diagrama 3: "sin IP pública,
# Shielded VM, Workload Identity"). En Autopilot Google administra los nodos:
# Shielded VM, Workload Identity y auto-reparación vienen activados siempre.

locals {
  # Sin sufijo, el nombre de la convención. El sufijo existe para un segundo
  # clúster en el mismo proyecto (el de DR): cambia también la cuenta de los nodos.
  suffix = var.name_suffix == "" ? "" : "-${var.name_suffix}"
  name   = "bnt-${var.env}-app-gke${local.suffix}"

  # Roles mínimos para que los nodos escriban logs y métricas y bajen imágenes.
  node_roles = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
    "roles/artifactregistry.reader",
  ])
}

# Cuenta propia para los nodos: la cuenta por defecto de Compute tiene el rol
# Editor sobre todo el proyecto (CIS 4.1).
resource "google_service_account" "nodes" {
  project      = var.project_id
  account_id   = "bnt-${var.env}-gke-nodes${local.suffix}"
  display_name = "Nodos de ${local.name}"
}

resource "google_project_iam_member" "nodes" {
  for_each = local.node_roles

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

# CIS 1.6 y 1.8: GKE crea los nodos con la cuenta propia.
# Para eso la cuenta de apply debe poder actuar como la cuenta de los nodos: se
# le da solo sobre esa cuenta, no sobre el proyecto (0-bootstrap ya no da
# roles/iam.serviceAccountUser de proyecto).
resource "google_service_account_iam_member" "apply_act_as" {
  service_account_id = google_service_account.nodes.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${var.apply_service_account}"
}

resource "google_container_cluster" "this" {
  # Autopilot fija la mayoría de los controles que checkov revisa en clústeres
  # Standard (node pools, imagen de nodos, Shielded VM, metadata server, etc.).
  # Los que no aplican a Autopilot se suprimen con su motivo:
  #checkov:skip=CKV_GCP_65:Google Groups para RBAC requiere un dominio de Google Workspace de Banorte (pendiente 4)
  #checkov:skip=CKV_GCP_24:PodSecurityPolicy fue retirada de Kubernetes; Autopilot aplica sus propias políticas de seguridad de pods
  #checkov:skip=CKV_GCP_12:Autopilot usa siempre GKE Dataplane V2, que aplica NetworkPolicy; no se configura network_policy
  #checkov:skip=CKV_GCP_61:Autopilot administra la visibilidad intranodo; los flow logs con muestreo completo ya están en la subred (3-networks)
  #checkov:skip=CKV_GCP_69:Autopilot usa siempre el GKE metadata server (Workload Identity); no hay node_config que configurar
  project  = var.project_id
  name     = local.name
  location = var.region

  enable_autopilot = true

  network    = var.network_self_link
  subnetwork = var.subnet_self_link

  # Pods y services usan los rangos reservados en 3-networks (ADR 0003).
  ip_allocation_policy {
    cluster_secondary_range_name  = var.pods_range_name
    services_secondary_range_name = var.services_range_name
  }

  # Nodos sin IP pública (regla 1). La salida a internet es por el Cloud NAT
  # del spoke.
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
  }

  # El plano de control solo acepta a los rangos autorizados. Con la lista
  # vacía, nadie desde internet puede usar kubectl contra el clúster.
  master_authorized_networks_config {
    dynamic "cidr_blocks" {
      for_each = var.master_authorized_cidrs
      content {
        cidr_block   = cidr_blocks.value
        display_name = "autorizado-${cidr_blocks.key}"
      }
    }
  }

  # Endpoint DNS del plano de control: quien llega se autentica con su
  # identidad de Google y necesita el permiso container.clusters.connect; no
  # depende de listas de IP. Por defecto solo acepta tráfico desde dentro de
  # Google Cloud. Abrirlo a internet permite que el pipeline despliegue
  # (ADR 0013).
  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = var.dns_endpoint_external_access
    }
  }

  # Sin certificados de cliente: la autenticación es con IAM de Google.
  master_auth {
    client_certificate_config {
      issue_client_certificate = false
    }
  }

  # Secrets de Kubernetes cifrados con llave propia (regla 4).
  database_encryption {
    state    = "ENCRYPTED"
    key_name = var.secrets_kms_key
  }

  # Solo imágenes firmadas: el clúster aplica la política de Binary
  # Authorization del proyecto, que vive en 2-security (ADR 0011).
  binary_authorization {
    evaluation_mode = "PROJECT_SINGLETON_POLICY_ENFORCE"
  }

  release_channel {
    channel = var.release_channel
  }

  # Los nodos usan la cuenta propia, no la de Compute por defecto.
  cluster_autoscaling {
    auto_provisioning_defaults {
      service_account   = google_service_account.nodes.email
      boot_disk_kms_key = var.encrypt_boot_disks ? var.secrets_kms_key : null
      oauth_scopes      = ["https://www.googleapis.com/auth/cloud-platform"]
    }
  }

  resource_labels     = var.labels
  deletion_protection = var.deletion_protection

  # GKE solo acepta una llave de la misma región que el clúster. Sin esto, un
  # clúster de us-east4 con la llave de us-central1 pasaría el plan y fallaría
  # a media creación.
  lifecycle {
    precondition {
      condition     = split("/", var.secrets_kms_key)[3] == var.region
      error_message = "secrets_kms_key debe ser una llave de la misma región que el clúster (${var.region})."
    }
  }

  depends_on = [google_project_iam_member.nodes, google_service_account_iam_member.apply_act_as]
}
