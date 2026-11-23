# Filestore (NFS administrado): solo IP privada por Private Service Access,
# cifrado con llave propia (regla 4) y montaje restringido a rangos privados.
#
# DEPENDENCIAS PENDIENTES (fuera de este módulo; las hace otra tarea):
#   2-security/apis.tf     habilitar file.googleapis.com.
#   2-security/agents.tf   crear el service agent de Filestore
#                          (google_project_service_identity con file.googleapis.com).
#   2-security/main.tf     agregar la llave "filestore" a data_keys con permiso
#                          para ese agente. Las llaves de KMS no se borran nunca.
#   0-bootstrap            rol de Filestore para la cuenta de apply (probable
#                          roles/file.editor; también en apply_grantable_roles de
#                          iam.tf) y de lectura para la de plan (roles/file.viewer).
#                          Los nombres de los roles no se confirmaron.
# Nadie llama a este módulo todavía: cuesta demasiado para el sandbox.
locals {
  # El proveedor pide el nombre de la VPC, no su ID completo.
  network_name = element(split("/", var.network_id), length(split("/", var.network_id)) - 1)
}

# La conexión PSA vive en otra etapa, así que no hay dependencia directa: este
# recurso hace que la instancia espere al valor de psa_connection (igual que
# en cloud-sql).
resource "terraform_data" "psa" {
  input = var.psa_connection
}

resource "google_filestore_instance" "this" {
  project  = var.project_id
  name     = var.name
  location = var.location
  tier     = var.tier
  labels   = var.labels

  kms_key_name                = var.kms_key
  deletion_protection_enabled = var.deletion_protection

  file_shares {
    name        = var.file_share_name
    capacity_gb = var.capacity_gb

    nfs_export_options {
      ip_ranges   = var.nfs_ip_ranges
      access_mode = var.access_mode
      squash_mode = var.squash_mode
    }
  }

  networks {
    network      = local.network_name
    modes        = ["MODE_IPV4"]
    connect_mode = "PRIVATE_SERVICE_ACCESS"
  }

  depends_on = [terraform_data.psa]
}
