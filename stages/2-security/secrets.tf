# Secreto para la clave compartida (PSK) de la HA VPN real hacia la oficina.
# 3-networks lo lee con vpn_shared_secret_id cuando se configura la VPN real.
#
# Terraform crea el secreto VACÍO: el valor lo carga una persona de
# gcp-seguridad-admins cuando Banorte lo entregue (ver
# docs/runbooks/cargar-secreto-vpn.md). Generarlo aquí lo dejaría en el estado.
# Esa carga manual es deuda documentada (regla 6, ADR 0008).
resource "google_secret_manager_secret" "vpn_psk" {
  project   = var.project_id
  secret_id = "bnt-common-vpn-psk"
  labels    = merge(local.base_labels, { env = "common" })

  # Réplicas solo en las dos regiones permitidas, cada una cifrada con la
  # llave de su región (CMEK).
  replication {
    user_managed {
      replicas {
        location = "us-central1"
        customer_managed_encryption {
          kms_key_name = module.kms["common-usc1"].key_ids["secrets"]
        }
      }
      replicas {
        location = "us-east4"
        customer_managed_encryption {
          kms_key_name = module.kms["common-use4"].key_ids["secrets"]
        }
      }
    }
  }

  # El agente de Secret Manager necesita permiso sobre las llaves antes de
  # crear el secreto.
  depends_on = [module.kms, google_project_service_identity.secret_manager]
}
