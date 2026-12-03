resource "google_compute_instance_template" "this" {
  project      = var.project_id
  name_prefix  = "${var.name}-"
  region       = var.region
  machine_type = "e2-standard-2"
  labels       = var.labels

  disk {
    source_image = var.source_image
    boot         = true
    auto_delete  = true

    disk_encryption_key {
      kms_key_self_link = var.kms_key
    }
  }

  network_interface {
    subnetwork = var.subnetwork
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    serial-port-enable     = "FALSE"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_health_check" "this" {
  project             = var.project_id
  name                = "${var.name}-hc"
  check_interval_sec  = 15
  timeout_sec         = 5
  unhealthy_threshold = 4

  http_health_check {
    port         = 8080
    request_path = "/healthz"
  }

  log_config {
    enable = true
  }
}

resource "google_compute_region_instance_group_manager" "this" {
  project            = var.project_id
  region             = var.region
  name               = var.name
  base_instance_name = var.name

  version {
    instance_template = google_compute_instance_template.this.self_link_unique
  }

  named_port {
    name = "http"
    port = 8080
  }

  auto_healing_policies {
    health_check      = google_compute_health_check.this.id
    initial_delay_sec = 180
  }
}

resource "google_compute_region_autoscaler" "this" {
  project = var.project_id
  region  = var.region
  name    = "${var.name}-autoscale"
  target  = google_compute_region_instance_group_manager.this.id

  autoscaling_policy {
    min_replicas    = 2
    max_replicas    = 4
    cooldown_period = 120

    cpu_utilization {
      target = 0.65
    }
  }
}
