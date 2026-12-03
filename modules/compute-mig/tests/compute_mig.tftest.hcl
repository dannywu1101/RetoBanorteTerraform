mock_provider "google" {}

variables {
  project_id   = "bnt-sandbox-test"
  name         = "bnt-prod-app-mig"
  region       = "us-central1"
  subnetwork   = "projects/bnt-sandbox-test/regions/us-central1/subnetworks/bnt-prod-app-snet"
  source_image = "projects/bnt-sandbox-test/global/images/bnt-app-v1"
  kms_key      = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-prod-keyring/cryptoKeys/gke"
  labels = {
    env         = "prod"
    app         = "mig"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "vm_privada_shielded_con_cmek" {
  command = plan

  assert {
    condition     = length(google_compute_instance_template.this.network_interface[0].access_config) == 0
    error_message = "La plantilla debe usar la subred privada sin IP pública."
  }

  assert {
    condition = alltrue([
      google_compute_instance_template.this.shielded_instance_config[0].enable_secure_boot,
      google_compute_instance_template.this.shielded_instance_config[0].enable_vtpm,
      google_compute_instance_template.this.shielded_instance_config[0].enable_integrity_monitoring,
      google_compute_instance_template.this.disk[0].disk_encryption_key[0].kms_key_self_link == var.kms_key,
    ])
    error_message = "El grupo debe usar Shielded VM y proteger el disco con CMEK."
  }
}

run "grupo_regional_con_autoescalado_y_autorreparacion" {
  command = plan

  assert {
    condition = (
      google_compute_region_instance_group_manager.this.region == var.region &&
      google_compute_region_instance_group_manager.this.auto_healing_policies[0].initial_delay_sec == 180 &&
      google_compute_health_check.this.http_health_check[0].request_path == "/healthz" &&
      google_compute_region_autoscaler.this.autoscaling_policy[0].min_replicas == 2 &&
      google_compute_region_autoscaler.this.autoscaling_policy[0].max_replicas == 4
    )
    error_message = "El MIG debe ser regional, verificar la salud de la app y ajustar de dos a cuatro instancias."
  }
}
