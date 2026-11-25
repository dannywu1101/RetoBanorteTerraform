# Servicio de Cloud Run interno (paso 4 del Diagrama 3: "sin IP pública,
# Workload Identity, solo imágenes firmadas").
#
# Sin acceso público, en dos capas:
#   1. Ingreso: solo interno (o interno + balanceador); INGRESS_TRAFFIC_ALL se
#      rechaza en variables.tf.
#   2. Invocación: el módulo solo crea google_cloud_run_v2_service_iam_member con
#      roles/run.invoker para cuentas de servicio y grupos. allUsers y
#      allAuthenticatedUsers se rechazan, e invoker_iam_disabled queda en false.
#      Un allUsers puesto fuera de Terraform lo debe frenar la política de
#      organización de 1-org (que aún no existe).
#
# Dependencias que este módulo NO crea (viven en 2-security y 0-bootstrap; sin
# ellas el apply falla):
#   - API run.googleapis.com habilitada.
#   - Llave KMS 'run' por keyring de entorno, en la misma región del servicio.
#   - Identidad del agente de Cloud Run (service-<n>@serverless-robot-prod) con
#     roles/cloudkms.cryptoKeyEncrypterDecrypter sobre esa llave.
#   - Permiso de la cuenta de apply de Terraform: roles/run.admin. El
#     iam.serviceAccountUser sobre la cuenta de este módulo lo da el propio
#     módulo (apply_act_as, CIS 1.6).
#   - La imagen de la PLATAFORMA debe estar firmada, no solo el índice: Cloud
#     Run resuelve el índice y comprueba ese digest (el workflow Build firma
#     los dos).
#   Comprobado en dev: no hizo falta roles/compute.networkUser para Direct VPC
#   egress ni otro rol para que Cloud Run evalúe Binary Authorization.

locals {
  name = "bnt-${var.env}-run-${var.name}"
}

# Cuenta propia: la de Compute por defecto tiene el rol Editor (CIS 4.1).
# Sin llaves; la identidad del servicio la aporta Cloud Run.
resource "google_service_account" "this" {
  project      = var.project_id
  account_id   = local.name
  display_name = "Servicio ${local.name}"
}

resource "google_project_iam_member" "sa" {
  for_each = var.service_account_roles

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.this.email}"
}

# CIS 1.6 y 1.8: el servicio corre con la cuenta propia. Para eso la cuenta de
# apply debe poder actuar como la cuenta del servicio; se le da solo sobre esa
# cuenta, no sobre el proyecto (0-bootstrap ya no da roles/iam.serviceAccountUser
# de proyecto).
resource "google_service_account_iam_member" "apply_act_as" {
  service_account_id = google_service_account.this.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${var.apply_service_account}"
}

resource "google_cloud_run_v2_service" "this" {
  project  = var.project_id
  name     = local.name
  location = var.region
  labels   = var.labels

  ingress             = var.ingress
  deletion_protection = var.deletion_protection

  # Nadie llama al servicio sin permiso de IAM (la comprobación nunca se apaga).
  invoker_iam_disabled = false

  # Solo imágenes firmadas: aplica la política de Binary Authorization del
  # proyecto (2-security). Esa política bloquea por defecto, así que en Cloud
  # Run bloquea también en dev (decisión aceptada). Sin variable para apagarlo.
  binary_authorization {
    use_default = true
  }

  template {
    service_account = google_service_account.this.email

    # Imagen cifrada con llave propia (regla 4).
    encryption_key = var.kms_key

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    # Direct VPC egress: la instancia toma una IP privada de la subred del
    # entorno, sin conector (que cuesta aunque no haya tráfico). Sin IP pública.
    vpc_access {
      egress = var.egress

      network_interfaces {
        network    = var.network_id
        subnetwork = var.subnet_id
      }
    }

    containers {
      image = var.image

      ports {
        container_port = var.container_port
      }

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
        cpu_idle = true
      }
    }
  }

  # La API devuelve un bloque scaling a nivel de servicio (con ceros) que este
  # módulo no declara; sin esto cada plan querría quitarlo y el drift diario
  # daría un falso positivo (visto el 23 nov 2026). El escalado que sí se
  # administra es el de la plantilla (template.scaling).
  lifecycle {
    ignore_changes = [scaling]
  }

  depends_on = [google_project_iam_member.sa, google_service_account_iam_member.apply_act_as]
}

# Único camino para invocar el servicio. for_each sobre el conjunto de miembros.
resource "google_cloud_run_v2_service_iam_member" "invoker" {
  for_each = toset(var.invoker_members)

  project  = google_cloud_run_v2_service.this.project
  location = google_cloud_run_v2_service.this.location
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = each.value
}
