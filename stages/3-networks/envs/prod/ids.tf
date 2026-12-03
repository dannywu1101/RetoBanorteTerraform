variable "ids_reserve_range" {
  description = "Agrega 10.30.224.0/20 a Private Service Access para Cloud IDS. Conservar el rango al retirar los endpoints."
  type        = bool
  default     = false
}

variable "ids_enabled" {
  description = "Habilita endpoints de Cloud IDS y espejado de las subredes de cargas de prod."
  type        = bool
  default     = false

  validation {
    condition     = !var.ids_enabled || (var.ids_reserve_range && var.psa_cidr != null)
    error_message = "Cloud IDS requiere ids_reserve_range y la conexión Private Service Access de prod."
  }
}

resource "google_compute_global_address" "ids" {
  count   = var.ids_reserve_range ? 1 : 0
  project = local.project_id
  name    = "bnt-prod-net-ids-range"
  network = module.spoke.network_id
  purpose = "VPC_PEERING"

  address_type  = "INTERNAL"
  address       = "10.30.224.0"
  prefix_length = 20
  labels        = local.labels
}

resource "google_project_service" "ids" {
  count   = var.ids_enabled ? 1 : 0
  project = local.project_id
  service = "ids.googleapis.com"

  disable_on_destroy = false
}

resource "google_cloud_ids_endpoint" "prod" {
  for_each = var.ids_enabled ? var.subnets : {}

  project  = local.project_id
  name     = "bnt-prod-net-ids-${each.key}"
  location = "${each.value.region}-a"
  network  = module.spoke.network_id
  severity = "MEDIUM"

  depends_on = [module.spoke, google_project_service.ids]
}

resource "google_compute_packet_mirroring" "ids" {
  for_each = google_cloud_ids_endpoint.prod

  project = local.project_id
  region  = var.subnets[each.key].region
  name    = "bnt-prod-net-ids-${each.key}-mirror"

  network {
    url = module.spoke.network_self_link
  }

  collector_ilb {
    url = each.value.endpoint_forwarding_rule
  }

  mirrored_resources {
    subnetworks {
      url = module.spoke.subnets[each.key].self_link
    }
  }
}
